#!/usr/bin/env bash
# Check README.md and docs/ against the convention in docs/reference/docs.md.
# The reasoning is in docs/adr/20261222-docs-convention.md.
set -euo pipefail

usage() {
    cat <<'EOF'
usage: scripts/check-doc-layout.sh [--warn] [<root>]

Checks the repo at <root>, default the current directory:

  - README.md has at most 150 lines, a title, one paragraph under it, and
    the sections Status, Quick start, Develop and Docs in that order
  - the Docs section links docs/README.md
  - docs/README.md links every docs/**/*.md, and links docs/adr/ as a folder
  - every relative link and heading anchor in README.md and docs/** resolves

Each problem prints as path:line: message, and the check exits 1.
--warn prints the same problems and exits 0, for a repo that has not
restructured its docs yet.
EOF
}

warn=false
root="."

while [ $# -gt 0 ]; do
    case "$1" in
        --warn)
            warn=true
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            printf 'check-doc-layout: unknown argument: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
        *)
            root=$1
            ;;
    esac
    shift
done

cd "$root" 2>/dev/null || { printf 'check-doc-layout: no such directory: %s\n' "$root" >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

find . \( -name .git -o -name node_modules \) -prune -o -print \
    | sed 's|^\./||' > "$tmp/paths"

: > "$tmp/docs"
if [ -d docs ]; then
    find docs -type f -name '*.md' | LC_ALL=C sort > "$tmp/docs"
fi

set -- "$tmp/paths"
[ -f README.md ] && set -- "$@" README.md
while IFS= read -r doc; do
    set -- "$@" "$doc"
done < "$tmp/docs"

cat > "$tmp/check.awk" <<'AWK'
function problem(where, msg) {
    print where ": " msg
    problems++
}

function trim(s) {
    sub(/^[ \t]+/, "", s)
    sub(/[ \t]+$/, "", s)
    return s
}

function fence_marker(line) {
    if (line ~ /^[ \t]*```/) return "`"
    if (line ~ /^[ \t]*~~~/) return "~"
    return ""
}

function in_code(line,    m) {
    m = fence_marker(line)
    if (fence == "") {
        if (m == "") return 0
        fence = m
        return 1
    }
    if (m == fence) fence = ""
    return 1
}

function heading_level(line) {
    if (line !~ /^#+[ \t]/) return 0
    match(line, /^#+/)
    return RLENGTH > 6 ? 0 : RLENGTH
}

function heading_text(line) {
    sub(/^#+[ \t]+/, "", line)
    sub(/[ \t]+#+[ \t]*$/, "", line)
    return trim(line)
}

function slug(text,    s, out, i, c) {
    s = tolower(text)
    gsub(/\]\([^)]*\)/, "]", s)
    out = ""
    for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == " ") out = out "-"
        else if (index(PUNCT, c) == 0) out = out c
    }
    return out
}

function load_anchors(file,    line, outer, base, n, key) {
    if (file in loaded) return
    loaded[file] = 1
    outer = fence
    fence = ""
    while ((getline line < file) > 0) {
        sub(/\r$/, "", line)
        if (in_code(line) || heading_level(line) == 0) continue
        base = slug(heading_text(line))
        n = seen[file SUBSEP base]++
        key = n == 0 ? base : base "-" n
        anchors[file SUBSEP key] = 1
    }
    close(file)
    fence = outer
}

function dirname(path) {
    if (path !~ /\//) return ""
    sub(/\/[^\/]*$/, "", path)
    return path
}

function normalize(path,    parts, n, i, out, depth, stack) {
    n = split(path, parts, "/")
    depth = 0
    for (i = 1; i <= n; i++) {
        if (parts[i] == "" || parts[i] == ".") continue
        if (parts[i] == "..") {
            if (depth == 0) return "\001"
            depth--
            continue
        }
        stack[++depth] = parts[i]
    }
    out = ""
    for (i = 1; i <= depth; i++) out = out (i > 1 ? "/" : "") stack[i]
    return out == "" ? "." : out
}

function resolve(from, target,    base) {
    gsub(/%20/, " ", target)
    if (target ~ /^\//) return normalize(substr(target, 2))
    base = dirname(from)
    return normalize(base == "" ? target : base "/" target)
}

function add_link(file, lnum, target, section) {
    target = trim(target)
    if (target ~ /^</) {
        sub(/^</, "", target)
        sub(/>.*$/, "", target)
    } else {
        sub(/[ \t].*$/, "", target)
    }
    if (target == "") return
    if (target ~ /^[A-Za-z][A-Za-z0-9+.-]*:/ || target ~ /^\/\//) return
    nlinks++
    link_file[nlinks] = file
    link_line[nlinks] = lnum
    link_target[nlinks] = target
    link_section[nlinks] = section
}

function scan_links(file, lnum, line, section,    rest) {
    gsub(/``([^`]|`[^`])*``/, "", line)
    gsub(/`[^`]*`/, "", line)
    if (match(line, /^[ \t]*\[[^]^][^]]*\]:[ \t]*[^ \t]/)) {
        rest = line
        sub(/^[ \t]*\[[^]^][^]]*\]:[ \t]*/, "", rest)
        add_link(file, lnum, rest, section)
        return
    }
    while (match(line, /\]\([^)]*\)/)) {
        add_link(file, lnum, substr(line, RSTART + 2, RLENGTH - 3), section)
        line = substr(line, RSTART + RLENGTH)
    }
}

BEGIN {
    PUNCT = "!\"#$%&'()*+,./:;<=>?@[\\]^`{|}~"
    split("Status|Quick start|Develop|Docs", want, "|")
    nwant = 4
    for (i = 1; i <= nwant; i++) wanted[want[i]] = i
}

FNR == 1 {
    file = FILENAME
    first = (NR == 1)
    fence = ""
    section = ""
    if (!first) nfiles++
}

first {
    exists[$0] = 1
    next
}

{
    sub(/\r$/, "")
    if (file == "README.md") readme_lines = FNR
    if (in_code($0)) next
    level = heading_level($0)
    if (file == "README.md") {
        if (level == 1) {
            titles++
            if (titles == 1 && headings == 0) title_line = FNR
            else problem("README.md:" FNR, "a second title; the README has one # heading")
        }
        if (level == 2) {
            section = heading_text($0)
            headings++
            h_text[headings] = section
            h_line[headings] = FNR
        }
        if (level == 0 && title_line && headings == 0 && trim($0) != "") has_intro = 1
    }
    scan_links(file, FNR, $0, section)
}

END {
    if (readme_lines == 0) {
        problem("README.md", "missing")
    } else {
        if (readme_lines > BUDGET)
            problem("README.md", readme_lines " lines; the budget is " BUDGET)
        if (!title_line)
            problem("README.md:1", "no # title before the first section")
        else if (!has_intro)
            problem("README.md:" title_line, "no paragraph under the title")
        last = 0
        for (i = 1; i <= headings; i++) {
            name = h_text[i]
            if (!(name in wanted)) {
                problem("README.md:" h_line[i], "section \"" name "\" is not one of Status, Quick start, Develop, Docs; move it into docs/")
                continue
            }
            if (name in found) {
                problem("README.md:" h_line[i], "section \"" name "\" appears twice")
                continue
            }
            found[name] = 1
            if (wanted[name] < last)
                problem("README.md:" h_line[i], "section \"" name "\" is out of order; the order is Status, Quick start, Develop, Docs")
            last = wanted[name]
        }
        for (i = 1; i <= nwant; i++)
            if (!(want[i] in found)) problem("README.md", "no \"" want[i] "\" section")
    }

    if (!("docs/README.md" in exists))
        problem("docs/README.md", "missing; it is the index of every doc")

    for (i = 1; i <= nlinks; i++) {
        target = link_target[i]
        anchor = ""
        if (index(target, "#")) {
            anchor = substr(target, index(target, "#") + 1)
            target = substr(target, 1, index(target, "#") - 1)
        }
        sub(/\?.*$/, "", target)
        path = target == "" ? link_file[i] : resolve(link_file[i], target)
        where = link_file[i] ":" link_line[i]
        if (path == "\001") {
            problem(where, "link " link_target[i] " points outside the repo")
            continue
        }
        if (!(path in exists)) {
            problem(where, "link " link_target[i] " points to " path ", which does not exist")
            continue
        }
        if (link_file[i] == "docs/README.md") indexed[path] = 1
        if (link_file[i] == "README.md" && link_section[i] == "Docs" && path == "docs/README.md")
            readme_links_index = 1
        if (anchor != "" && path ~ /\.md$/) {
            load_anchors(path)
            if (!((path SUBSEP tolower(anchor)) in anchors))
                problem(where, "link " link_target[i] ": " path " has no heading #" anchor)
        }
    }

    if (readme_lines > 0 && ("Docs" in found) && !readme_links_index)
        problem("README.md", "the Docs section does not link docs/README.md")

    if ("docs/README.md" in exists) {
        while ((getline doc < DOCS) > 0) {
            if (doc == "docs/README.md") continue
            if (doc ~ /^docs\/adr\//) { has_adr = 1; continue }
            if (!(doc in indexed)) problem(doc, "not linked from docs/README.md")
        }
        close(DOCS)
        if (has_adr && !("docs/adr" in indexed) && !("docs/adr/README.md" in indexed))
            problem("docs/README.md", "does not link the docs/adr/ folder")
    }

    if (problems) exit 1
    print nfiles " " nlinks
}
AWK

set +e
LC_ALL=C awk -v BUDGET=150 -v DOCS="$tmp/docs" -f "$tmp/check.awk" "$@" > "$tmp/out"
code=$?
set -e

if [ "$code" -eq 0 ]; then
    read -r files links < "$tmp/out"
    printf 'docs: ok (%s files, %s links)\n' "$files" "$links"
    exit 0
fi

if [ "$code" -ne 1 ]; then
    cat "$tmp/out" >&2
    printf 'check-doc-layout: awk failed with exit %s\n' "$code" >&2
    exit 2
fi

sed 's/^/docs: /' "$tmp/out" >&2
count="$(wc -l < "$tmp/out" | tr -d ' ')"
if $warn; then
    printf 'docs: %s problems; warn only, so drop --warn once they are fixed\n' "$count" >&2
    exit 0
fi
printf 'docs: %s problems; a repo mid-restructure can set CHECK_DOC_LAYOUT_FLAGS = --warn\n' "$count" >&2
exit 1
