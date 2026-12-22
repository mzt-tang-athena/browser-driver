#!/usr/bin/env python3
import fnmatch
import os
import re
import subprocess
import sys

ACK_VAR = "NO_COMMENTS_ACK"
EXIT_COMMENTS = 3
LIST_CAP = 20

HASH = ("#",)
SLASH = ("//", "/*", "{/*")
HTML = ("<!--",)

STYLE_BY_EXT = {
    ".py": HASH, ".sh": HASH, ".bash": HASH, ".zsh": HASH, ".rb": HASH,
    ".rake": HASH, ".mk": HASH, ".yml": HASH, ".yaml": HASH, ".toml": HASH,
    ".dockerfile": HASH,
    ".js": SLASH, ".jsx": SLASH, ".ts": SLASH, ".tsx": SLASH, ".mjs": SLASH,
    ".cjs": SLASH, ".go": SLASH, ".rs": SLASH, ".java": SLASH, ".kt": SLASH,
    ".swift": SLASH, ".c": SLASH, ".h": SLASH, ".cc": SLASH, ".cpp": SLASH,
    ".css": SLASH, ".scss": SLASH,
    ".html": HTML,
}
STYLE_BY_NAME = {
    "makefile": HASH, "gnumakefile": HASH,
    "dockerfile": HASH, "containerfile": HASH,
}
STYLE_BY_INTERPRETER = {
    "sh": HASH, "bash": HASH, "zsh": HASH, "dash": HASH, "ksh": HASH,
    "ruby": HASH, "node": SLASH, "nodejs": SLASH,
}

SKIP_DIRS = {"vendor", "node_modules", "dist", "build", "docs"}
SKIP_EXTS = {".md", ".mdx", ".markdown", ".txt", ".rst", ".adoc"}
SKIP_NAMES = ("*.min.*", "pnpm-lock.yaml")
TEMPLATE_LIST = "scripts/template-files.txt"

DIRECTIVES = re.compile(
    r"(?:"
    r"-\*-|(?:en)?coding\s*[:=]|shellcheck\s|eslint-(?:disable|enable)"
    r"|@ts-(?:expect-error|ignore|nocheck|check)|prettier-ignore"
    r"|biome-ignore|(?:istanbul|c8|v8)\s+ignore|noqa|type:\s*ignore"
    r"|pylint:\s*disable|nolint|[#@]\s*sourceMappingURL|@vite-ignore"
    r"|syntax=|frozen_string_literal|go:|\+build|/\s*<reference"
    r"|swiftlint:|deno-lint-ignore|@(?:vitest|jest)-environment"
    r")",
    re.IGNORECASE,
)

RANGE_HEADER = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@")


class GuardError(Exception):
    pass


def git(*args, ok=(0,)):
    result = subprocess.run(
        ["git", *args], capture_output=True, text=True, errors="replace"
    )
    if result.returncode not in ok:
        raise GuardError("git %s: %s" % (args[0], result.stderr.strip()))
    return result.stdout


def git_ok(*args):
    return subprocess.run(
        ["git", *args], capture_output=True, text=True
    ).returncode == 0


def is_zero(sha):
    return not sha.strip("0")


def base_for(local_sha, remote_sha):
    args = ["rev-list", "--parents", local_sha, "--not", "--remotes"]
    if not is_zero(remote_sha) and git_ok(
        "cat-file", "-e", remote_sha + "^{commit}"
    ):
        args.append(remote_sha)
    rows = [line.split() for line in git(*args).splitlines()]
    if not rows:
        return None
    added = {row[0] for row in rows}
    edge = sorted({p for row in rows for p in row[1:] if p not in added})
    if not edge:
        raise GuardError(
            "no default branch or other remote branch to compare a new "
            "branch with"
        )
    tips = git("merge-base", "--independent", *edge).split()
    if len(tips) == 1:
        return tips[0]
    if len(tips) == 2:
        merged = git("merge-tree", "--write-tree", *tips, ok=(0, 1))
        return merged.splitlines()[0]
    raise GuardError("the push builds on %d unrelated remote tips" % len(tips))


def is_skipped(path):
    parts = path.split("/")
    if any(part in SKIP_DIRS for part in parts[:-1]):
        return True
    name = parts[-1]
    if os.path.splitext(name)[1].lower() in SKIP_EXTS:
        return True
    return any(fnmatch.fnmatch(name, pattern) for pattern in SKIP_NAMES)


def template_paths(local_sha):
    blob = subprocess.run(
        ["git", "cat-file", "blob", "%s:%s" % (local_sha, TEMPLATE_LIST)],
        capture_output=True, text=True, errors="replace",
    )
    if blob.returncode != 0:
        return set()
    listed = []
    for line in blob.stdout.splitlines():
        path = line.split("#", 1)[0].strip()
        if path:
            listed.append(path)
    if not listed:
        return set()
    listed.sort()
    tree = subprocess.run(
        ["git", "ls-tree", "--name-only", local_sha, "--", *listed],
        capture_output=True, text=True, errors="replace",
    )
    if tree.returncode != 0:
        return set()
    return {line for line in tree.stdout.splitlines() if line}


def shebang_style(local_sha, path):
    blob = subprocess.run(
        ["git", "cat-file", "blob", "%s:%s" % (local_sha, path)],
        capture_output=True,
    )
    if blob.returncode != 0:
        return None
    first = blob.stdout.split(b"\n", 1)[0].decode("utf-8", "replace")
    if not first.startswith("#!"):
        return None
    tokens = first[2:].split()
    if not tokens:
        return None
    interpreter = os.path.basename(tokens[0])
    if interpreter == "env":
        rest = [t for t in tokens[1:] if not t.startswith("-") and "=" not in t]
        if not rest:
            return None
        interpreter = os.path.basename(rest[0])
    if re.match(r"python[\d.]*$", interpreter):
        return HASH
    return STYLE_BY_INTERPRETER.get(interpreter)


def style_for(local_sha, path):
    name = os.path.basename(path).lower()
    if name in STYLE_BY_NAME or name.startswith("dockerfile."):
        return HASH
    ext = os.path.splitext(name)[1]
    if ext in STYLE_BY_EXT:
        return STYLE_BY_EXT[ext]
    if ext == "":
        return shebang_style(local_sha, path)
    return None


def is_comment(text, markers):
    stripped = text.strip()
    for marker in markers:
        if not stripped.startswith(marker):
            continue
        if markers is HASH:
            if stripped.startswith("#{"):
                return False
            if stripped.startswith("#!"):
                return False
        return not DIRECTIVES.match(stripped[len(marker):].strip())
    return False


def scan(diff, style_of):
    found = []
    path = None
    markers = None
    in_hunk = False
    line_no = 0
    added = []
    removed = 0

    def close_hunk():
        nonlocal added, removed
        found.extend(added[removed:])
        added = []
        removed = 0

    for line in diff.splitlines():
        if line.startswith("diff --git "):
            close_hunk()
            in_hunk = False
            path = None
            markers = None
            continue
        if not in_hunk:
            if line.startswith("+++ "):
                target = line[4:].split("\t")[0]
                if target.startswith("b/") and not target.startswith('b/"'):
                    path = target[2:]
                    markers = None if is_skipped(path) else style_of(path)
            elif line.startswith("@@"):
                in_hunk = True
        if line.startswith("@@"):
            close_hunk()
            header = RANGE_HEADER.match(line)
            line_no = int(header.group(1)) if header else 0
            continue
        if not in_hunk or markers is None:
            continue
        if line.startswith("+"):
            if is_comment(line[1:], markers):
                added.append((path, line_no, line[1:].strip()))
            line_no += 1
        elif line.startswith("-"):
            if is_comment(line[1:], markers):
                removed += 1
    close_hunk()
    return found


def diff_comments(local_sha, remote_sha):
    base = base_for(local_sha, remote_sha)
    if base is None:
        return []
    skip = template_paths(local_sha)
    diff = git(
        "-c", "core.quotePath=false", "-c", "diff.renames=true",
        "diff", "-U0", "--no-color",
        "--no-ext-diff", "--diff-filter=AMR",
        "--src-prefix=a/", "--dst-prefix=b/", base, local_sha,
    )
    return scan(
        diff,
        lambda path: None if path in skip else style_for(local_sha, path),
    )


def parse_pushes(stream):
    for raw in stream:
        fields = raw.split()
        if len(fields) != 4:
            continue
        local_ref, local_sha, remote_ref, remote_sha = fields
        if is_zero(local_sha) or local_ref.startswith("refs/tags/"):
            continue
        if remote_ref.startswith("refs/tags/"):
            continue
        yield local_sha, remote_sha


def run(stream):
    flagged = []
    seen = set()
    for local_sha, remote_sha in parse_pushes(stream):
        for item in diff_comments(local_sha, remote_sha):
            if item not in seen:
                seen.add(item)
                flagged.append(item)
    if not flagged:
        return 0
    if os.environ.get(ACK_VAR) == "1":
        sys.stderr.write(
            "no-comments: %s=1, letting %d comment line(s) through\n"
            % (ACK_VAR, len(flagged))
        )
        return 0
    out = ["no-comments: this push adds %d comment line(s):" % len(flagged)]
    for path, number, text in flagged[:LIST_CAP]:
        out.append("%s:%d: %s" % (path, number, text))
    if len(flagged) > LIST_CAP:
        out.append("...and %d more" % (len(flagged) - LIST_CAP))
    out.append("Delete them. Put the reason in a name, the README,")
    out.append("or the PR body.")
    out.append("To keep one on purpose, push again with:")
    out.append("  %s=1 git push" % ACK_VAR)
    sys.stderr.write("\n".join(out) + "\n")
    return EXIT_COMMENTS


def main():
    try:
        return run(sys.stdin)
    except Exception as error:
        message = " ".join(str(error).split())
        sys.stderr.write(
            "no-comments: warning: guard skipped (%s)\n" % message
        )
        return 0


if __name__ == "__main__":
    sys.exit(main())
