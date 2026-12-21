#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

unset GIT_DIR GIT_WORK_TREE GIT_IMPLICIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE \
    GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE \
    GIT_PREFIX GIT_SHALLOW_FILE GIT_GRAFT_FILE NO_COMMENTS_ACK

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

assertions=0
out=""
rc=0

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

pass() {
    assertions=$((assertions + 1))
}

[ -f "$root/hooks/pre-push" ] || fail "no hooks/pre-push"
[ -f "$root/scripts/check-new-comments.py" ] || fail "no scripts/check-new-comments.py"
for path in hooks/pre-push scripts/check-new-comments.py scripts/test-no-comments.sh; do
    grep -qx "$path" "$here/template-files.txt" \
        || fail "template-files.txt does not list $path"
    pass
done
[ -x "$root/hooks/pre-push" ] || fail "hooks/pre-push is not executable"
pass

remote="$tmp/remote.git"
repo="$tmp/repo"
git init -q --bare -b main "$remote"
git init -q -b main "$repo"
mkdir -p "$repo/hooks" "$repo/scripts"
cp "$root/hooks/pre-push" "$repo/hooks/pre-push"
cp "$root/scripts/check-new-comments.py" "$repo/scripts/"
printf '#!/usr/bin/env bash\n# old note\necho one\n' > "$repo/old.sh"
printf 'export const a = 1\n' > "$repo/keep.ts"
printf 'hooks/pre-push.local\nrecord.txt\nflag.txt\n' >> "$repo/.git/info/exclude"
git -C "$repo" add -A
git -C "$repo" commit -qm "base"
git -C "$repo" remote add origin "$remote"
git -C "$repo" push -q origin main
git -C "$repo" remote set-head origin main
git -C "$repo" config core.hooksPath hooks

put() {
    mkdir -p "$(dirname "$repo/$1")"
    printf '%b' "$2" > "$repo/$1"
}

start() {
    git -C "$repo" checkout -q -B "$1" main
}

commit_all() {
    git -C "$repo" add -A
    git -C "$repo" commit -qm "$1"
}

push() {
    local ref=$1 dir=${2:-$repo}
    set +e
    out="$(git -C "$dir" push origin "HEAD:refs/heads/$ref" 2>&1)"
    rc=$?
    set -e
}

on_remote() {
    git -C "$remote" rev-parse -q --verify "refs/heads/$1" >/dev/null 2>&1
}

expect_passed() {
    [ "$rc" -eq 0 ] || fail "$1: push was refused: $out"
    on_remote "$1" || fail "$1: the branch never reached the remote"
    pass
}

expect_refused() {
    [ "$rc" -ne 0 ] || fail "$1: push was accepted: $out"
    ! on_remote "$1" || fail "$1: the branch reached the remote"
    pass
}

expect_out() {
    case "$out" in
        *"$2"*) pass ;;
        *) fail "$1: output lacks '$2': $out" ;;
    esac
}

expect_no_out() {
    case "$out" in
        *"$2"*) fail "$1: output has '$2': $out" ;;
        *) pass ;;
    esac
}

start refuse-hash
put a.sh '#!/usr/bin/env bash\n# why this\necho hi\n'
commit_all "add a comment"
push refuse-hash
expect_refused refuse-hash
expect_out refuse-hash 'adds 1 comment line(s)'
expect_out refuse-hash 'a.sh:2: # why this'
expect_out refuse-hash 'NO_COMMENTS_ACK=1 git push'

start refuse-every-style
put view.tsx 'export const V = () => (\n  <div>\n    {/* note */}\n  </div>\n)\n'
put util.ts 'export const b = 2\n// note\n'
put page.html '<p>x</p>\n<!-- note -->\n'
put Dockerfile 'FROM scratch\n# note\n'
put Makefile 'all:\n\t@true\n# note\n'
put ci.yml 'on: push\n# note\n'
put cfg.toml 'a = 1\n# note\n'
put tool '#!/usr/bin/env python3\n# note\nprint(1)\n'
commit_all "comments in every style"
push refuse-every-style
expect_refused refuse-every-style
expect_out refuse-every-style 'adds 8 comment line(s)'
for spot in view.tsx:3 util.ts:2 page.html:2 Dockerfile:2 Makefile:3 ci.yml:2 cfg.toml:2 tool:2; do
    expect_out refuse-every-style "$spot: "
done

start pass-directives
put d.sh "#!/usr/bin/env bash\n# shellcheck disable=SC2086\necho \$1\n"
put d.py '#!/usr/bin/env python3\n# -*- coding: utf-8 -*-\n# pylint: disable=all\n# type: ignore\n# noqa: E501\nx = 1\n'
put d.ts '// @ts-expect-error\n/* eslint-disable no-console */\n// prettier-ignore\n// biome-ignore lint: x\n/* c8 ignore next */\n//# sourceMappingURL=a.js.map\n// @vite-ignore\n// @ts-nocheck\n'
put Dockerfile '# syntax=docker/dockerfile:1\nFROM scratch\n'
put d.rb '# frozen_string_literal: true\nputs <<~T\n#{x}\nT\n'
put d.go 'package a\n//nolint:errcheck\n//go:build linux\n'
put d.html '<!-- prettier-ignore -->\n'
commit_all "directives only"
push pass-directives
expect_passed pass-directives

start pass-skipped
put notes.md '# heading\n'
put vendor/x.sh '#!/usr/bin/env bash\n# note\n'
put node_modules/y.js '// note\n'
put dist/z.js '// note\n'
put build/z.js '// note\n'
put app.min.js '// note\n'
put docs/a.yml '# note\n'
put data.json '{}\n'
put plain 'x\n# note\n'
put sub/pnpm-lock.yaml '# note\n'
commit_all "skipped paths"
push pass-skipped
expect_passed pass-skipped

start pass-reword
put old.sh '#!/usr/bin/env bash\n# new note\necho one\n'
commit_all "reword"
push pass-reword
expect_passed pass-reword

start pass-rename-config
git -C "$repo" config diff.renames false
git -C "$repo" mv old.sh renamed.sh
commit_all "rename a commented file"
push pass-rename-config
expect_passed pass-rename-config
git -C "$repo" config --unset diff.renames

start refuse-reword-plus
put old.sh '#!/usr/bin/env bash\n# first\n# second\necho one\n'
commit_all "reword and add"
push refuse-reword-plus
expect_refused refuse-reword-plus
expect_out refuse-reword-plus 'adds 1 comment line(s)'
expect_out refuse-reword-plus 'old.sh:3: # second'
expect_no_out refuse-reword-plus 'old.sh:2:'

start refuse-reword-pairs-by-position
put old.sh '#!/usr/bin/env bash\n# extra\n# new note\necho one\n'
commit_all "reword after a new comment"
push refuse-reword-pairs-by-position
expect_refused refuse-reword-pairs-by-position
expect_out refuse-reword-pairs-by-position 'adds 1 comment line(s)'
expect_out refuse-reword-pairs-by-position 'old.sh:3: # new note'
expect_no_out refuse-reword-pairs-by-position 'old.sh:2:'

start refuse-plain-delete-then-add
put old.sh '#!/usr/bin/env bash\necho one\n'
put new.sh '#!/usr/bin/env bash\n# moved\n'
commit_all "moves a comment to another file"
push refuse-plain-delete-then-add
expect_refused refuse-plain-delete-then-add
expect_out refuse-plain-delete-then-add 'new.sh:2: # moved'

start pass-ack
put a.sh '#!/usr/bin/env bash\n# why this\n'
commit_all "deliberate comment"
NO_COMMENTS_ACK=1 push pass-ack
expect_passed pass-ack
expect_out pass-ack 'NO_COMMENTS_ACK=1'
expect_out pass-ack 'letting 1 comment line(s) through'

start refuse-ack-wrong-value
put a.sh '#!/usr/bin/env bash\n# why this\n'
commit_all "wrong acknowledgement"
NO_COMMENTS_ACK=yes push refuse-ack-wrong-value
expect_refused refuse-ack-wrong-value

start refuse-cap
{
    printf '#!/usr/bin/env bash\n'
    for i in $(seq 1 25); do printf '# note %s\n' "$i"; done
} > "$repo/big.sh"
commit_all "many comments"
push refuse-cap
expect_refused refuse-cap
expect_out refuse-cap 'adds 25 comment line(s)'
expect_out refuse-cap 'big.sh:21: # note 20'
expect_no_out refuse-cap 'big.sh:22:'
expect_out refuse-cap '...and 5 more'

start grow
put a.sh '#!/usr/bin/env bash\necho a\n'
commit_all "first"
push grow
expect_passed grow
put a.sh '#!/usr/bin/env bash\necho a\n# second\n'
commit_all "second adds a comment"
push grow
[ "$rc" -ne 0 ] || fail "grow: the second push was accepted: $out"
pass
expect_out grow 'a.sh:3: # second'
NO_COMMENTS_ACK=1 push grow
[ "$rc" -eq 0 ] || fail "grow: the acknowledged push was refused: $out"
pass
put b.sh '#!/usr/bin/env bash\necho b\n'
commit_all "third is clean"
push grow
[ "$rc" -eq 0 ] || fail "grow: an earlier acknowledged comment blocked a clean push: $out"
pass

clone2="$tmp/clone2"
git clone -q "$remote" "$clone2"
git -C "$clone2" checkout -q -b race origin/main
printf 'x\n' > "$clone2/other.txt"
git -C "$clone2" add -A
git -C "$clone2" commit -qm "someone else"
git -C "$clone2" push -q origin race
start race
put c.sh '#!/usr/bin/env bash\necho c\n'
commit_all "clean force"
set +e
out="$(git -C "$repo" push --force origin HEAD:refs/heads/race 2>&1)"
rc=$?
set -e
[ "$rc" -eq 0 ] || fail "race: a clean force push was refused: $out"
pass
git -C "$clone2" fetch -q origin
git -C "$clone2" checkout -q -B race2 origin/main
printf 'y\n' > "$clone2/other2.txt"
git -C "$clone2" add -A
git -C "$clone2" commit -qm "someone else again"
git -C "$clone2" push -q origin race2
start race2
put c.sh '#!/usr/bin/env bash\n# forced note\n'
commit_all "dirty force"
set +e
out="$(git -C "$repo" push --force origin HEAD:refs/heads/race2 2>&1)"
rc=$?
set -e
[ "$rc" -ne 0 ] || fail "race2: a dirty force push was accepted: $out"
pass
expect_out race2 'c.sh:2: # forced note'

start deletable
put e.sh '#!/usr/bin/env bash\necho e\n'
commit_all "to delete"
push deletable
expect_passed deletable
set +e
out="$(git -C "$repo" push origin ":refs/heads/deletable" 2>&1)"
rc=$?
set -e
[ "$rc" -eq 0 ] || fail "delete: the delete push was refused: $out"
expect_no_out delete 'no-comments: warning'
! on_remote deletable || fail "delete: the branch is still on the remote"
pass

start tagged
put t.sh '#!/usr/bin/env bash\n# tag note\n'
commit_all "commented commit"
git -C "$repo" tag v1
set +e
out="$(git -C "$repo" push origin v1 2>&1)"
rc=$?
set -e
[ "$rc" -eq 0 ] || fail "tag: the tag push was refused: $out"
pass

wt="$tmp/wt"
git -C "$repo" worktree add -q -b from-worktree "$wt" main
printf '#!/usr/bin/env bash\n# worktree note\n' > "$wt/w.sh"
git -C "$wt" add -A
git -C "$wt" commit -qm "worktree comment"
push from-worktree "$wt"
expect_refused from-worktree
expect_out from-worktree 'w.sh:2: # worktree note'

start repo-hook-runs
put f.sh '#!/usr/bin/env bash\necho f\n'
commit_all "clean"
cat > "$repo/hooks/pre-push.local" <<EOF
#!/usr/bin/env bash
echo "\$*" > "$repo/record.txt"
cat >> "$repo/record.txt"
exit "\$(cat "$repo/flag.txt")"
EOF
chmod +x "$repo/hooks/pre-push.local"
printf '0\n' > "$repo/flag.txt"
push repo-hook-runs
expect_passed repo-hook-runs
grep -q '^origin ' "$repo/record.txt" || fail "repo hook: got no remote name: $(cat "$repo/record.txt")"
pass
grep -q 'refs/heads/repo-hook-runs' "$repo/record.txt" \
    || fail "repo hook: got no push lines on stdin: $(cat "$repo/record.txt")"
pass

start repo-hook-fails
put f.sh '#!/usr/bin/env bash\necho g\n'
commit_all "clean again"
printf '1\n' > "$repo/flag.txt"
push repo-hook-fails
expect_refused repo-hook-fails

start repo-hook-skipped
put f.sh '#!/usr/bin/env bash\n# loud\n'
commit_all "comment with a repo hook"
rm -f "$repo/record.txt"
printf '0\n' > "$repo/flag.txt"
push repo-hook-skipped
expect_refused repo-hook-skipped
[ ! -e "$repo/record.txt" ] || fail "repo hook: ran after the guard refused"
pass
rm -f "$repo/hooks/pre-push.local"

start repo-hook-not-executable
put f.sh '#!/usr/bin/env bash\necho h\n'
commit_all "clean with a plain local hook"
printf '#!/usr/bin/env bash\nexit 1\n' > "$repo/hooks/pre-push.local"
push repo-hook-not-executable
expect_passed repo-hook-not-executable
expect_out repo-hook-not-executable 'is not executable; skipped'
rm -f "$repo/hooks/pre-push.local"

mkdir -p "$tmp/stub"
printf '#!/bin/sh\nexit 1\n' > "$tmp/stub/python3"
chmod +x "$tmp/stub/python3"
start guard-crash
put h.sh '#!/usr/bin/env bash\n# crash note\n'
commit_all "comment while the guard crashes"
set +e
out="$(PATH="$tmp/stub:$PATH" git -C "$repo" push origin HEAD:refs/heads/guard-crash 2>&1)"
rc=$?
set -e
expect_passed guard-crash
expect_out guard-crash 'warning: guard exited 1'

bogus=1111111111111111111111111111111111111111
zero=0000000000000000000000000000000000000000
set +e
out="$(cd "$repo" && printf 'refs/heads/x %s refs/heads/x %s\n' "$bogus" "$zero" \
    | python3 -I scripts/check-new-comments.py origin 2>&1)"
rc=$?
set -e
[ "$rc" -eq 0 ] || fail "internal error: guard exited $rc: $out"
pass
expect_out "internal error" 'no-comments: warning: guard skipped'
[ "$(printf '%s\n' "$out" | wc -l)" -eq 1 ] || fail "internal error: more than one line: $out"
pass

start guard-exit-code
put j.sh '#!/usr/bin/env bash\n# code note\n'
commit_all "one comment"
code_sha="$(git -C "$repo" rev-parse HEAD)"
set +e
out="$(cd "$repo" && printf 'refs/heads/x %s refs/heads/x %s\n' "$code_sha" "$zero" \
    | python3 -I scripts/check-new-comments.py origin 2>&1)"
rc=$?
set -e
[ "$rc" -eq 3 ] || fail "finding: guard exited $rc, want 3: $out"
pass
expect_out "finding" 'j.sh:2: # code note'

start pass-template-file
mkdir -p "$repo/scripts"
cp "$root/scripts/template-files.txt" "$repo/scripts/template-files.txt"
cp "$root/scripts/test-gate.sh" "$repo/scripts/test-gate.sh"
commit_all "take a template file with its comments"
push pass-template-file
expect_passed pass-template-file
expect_no_out pass-template-file 'NO_COMMENTS_ACK'
expect_no_out pass-template-file 'comment line(s)'

start refuse-unlisted
mkdir -p "$repo/scripts"
cp "$root/scripts/template-files.txt" "$repo/scripts/template-files.txt"
put local-note.sh '#!/usr/bin/env bash\n# local note\n'
commit_all "a comment outside the template list"
push refuse-unlisted
expect_refused refuse-unlisted
expect_out refuse-unlisted 'local-note.sh:2: # local note'

start guard-syntax-error
printf 'def broken(:\n' > "$repo/scripts/check-new-comments.py"
put i.sh '#!/usr/bin/env bash\n# syntax note\n'
commit_all "a corrupt guard and a comment"
push guard-syntax-error
expect_passed guard-syntax-error
[ "$(printf '%s\n' "$out" | grep -c 'no-comments: warning: guard exited 1')" -eq 1 ] \
    || fail "syntax error: expected one warning line: $out"
pass

lone="$tmp/lone"
git init -q -b main "$lone"
printf '#!/usr/bin/env bash\n# lone note\n' > "$lone/l.sh"
git -C "$lone" add -A
git -C "$lone" commit -qm "lone"
lone_sha="$(git -C "$lone" rev-parse HEAD)"
set +e
out="$(cd "$lone" && printf 'refs/heads/main %s refs/heads/main %s\n' "$lone_sha" "$zero" \
    | python3 -I "$root/scripts/check-new-comments.py" origin 2>&1)"
rc=$?
set -e
[ "$rc" -eq 0 ] || fail "no base: guard exited $rc: $out"
pass
expect_out "no base" 'no default branch'

mainline="$tmp/mainline"
git clone -q "$remote" "$mainline"

advance_main() {
    git -C "$mainline" checkout -q main
    git -C "$mainline" pull -q --ff-only origin main
    printf '#!/usr/bin/env bash\n# merged elsewhere %s\necho %s\n' "$1" "$1" > "$mainline/m-$1.sh"
    git -C "$mainline" add -A
    git -C "$mainline" commit -qm "main gains $1"
    git -C "$mainline" push -q origin main
}

push_lease() {
    local ref=$1
    set +e
    out="$(git -C "$repo" push --force-with-lease origin "HEAD:refs/heads/$ref" 2>&1)"
    rc=$?
    set -e
}

git -C "$repo" fetch -q origin
git -C "$repo" checkout -q -B main origin/main

start rebased-clean
put r1.sh '#!/usr/bin/env bash\necho r1\n'
commit_all "own clean work"
push rebased-clean
expect_passed rebased-clean
advance_main one
advance_main two
git -C "$repo" fetch -q origin
git -C "$repo" rebase -q origin/main
push_lease rebased-clean
expect_passed rebased-clean
expect_no_out rebased-clean 'comment line(s)'
expect_no_out rebased-clean 'merged elsewhere'

start rebased-dirty
put r2.sh '#!/usr/bin/env bash\necho r2\n'
commit_all "own clean work"
push rebased-dirty
expect_passed rebased-dirty
advance_main three
git -C "$repo" fetch -q origin
git -C "$repo" rebase -q origin/main
put r2.sh '#!/usr/bin/env bash\n# my own note\necho r2\n'
commit_all "own comment after the rebase"
push_lease rebased-dirty
[ "$rc" -ne 0 ] || fail "rebased-dirty: push was accepted: $out"
pass
expect_out rebased-dirty 'adds 1 comment line(s)'
expect_out rebased-dirty 'r2.sh:2: # my own note'
expect_no_out rebased-dirty 'merged elsewhere'

start merged-clean
put g1.sh '#!/usr/bin/env bash\necho g1\n'
commit_all "own clean work"
push merged-clean
expect_passed merged-clean
advance_main four
git -C "$repo" fetch -q origin
git -C "$repo" merge -q --no-edit origin/main
push merged-clean
expect_passed merged-clean
expect_no_out merged-clean 'merged elsewhere'

start merged-dirty
put g2.sh '#!/usr/bin/env bash\necho g2\n'
commit_all "own clean work"
push merged-dirty
expect_passed merged-dirty
advance_main five
git -C "$repo" fetch -q origin
git -C "$repo" merge -q --no-edit origin/main
put g2.sh '#!/usr/bin/env bash\n# my merged note\necho g2\n'
commit_all "own comment after the merge"
push merged-dirty
[ "$rc" -ne 0 ] || fail "merged-dirty: push was accepted: $out"
pass
expect_out merged-dirty 'adds 1 comment line(s)'
expect_out merged-dirty 'g2.sh:2: # my merged note'
expect_no_out merged-dirty 'merged elsewhere'

start merged-first-push
put g3.sh '#!/usr/bin/env bash\necho g3\n'
commit_all "own clean work"
advance_main six
git -C "$repo" fetch -q origin
git -C "$repo" merge -q --no-edit origin/main
push merged-first-push
expect_passed merged-first-push
expect_no_out merged-first-push 'merged elsewhere'

start comment-added-then-removed
put n.sh '#!/usr/bin/env bash\n# scaffolding note\necho n\n'
commit_all "adds a note"
put n.sh '#!/usr/bin/env bash\necho n\n'
commit_all "removes the note"
push comment-added-then-removed
expect_passed comment-added-then-removed

start two-commits-one-comment
put p.sh '#!/usr/bin/env bash\necho p\n'
commit_all "clean"
put q.sh '#!/usr/bin/env bash\n# q note\necho q\n'
commit_all "dirty"
push two-commits-one-comment
expect_refused two-commits-one-comment
expect_out two-commits-one-comment 'adds 1 comment line(s)'
expect_out two-commits-one-comment 'q.sh:2: # q note'

start stack-base
put s1.sh '#!/usr/bin/env bash\n# lower note\necho s1\n'
commit_all "lower branch, comment acknowledged"
NO_COMMENTS_ACK=1 push stack-base
expect_passed stack-base
git -C "$repo" fetch -q origin
git -C "$repo" checkout -q -B stack-top stack-base
put s2.sh '#!/usr/bin/env bash\necho s2\n'
commit_all "upper branch, clean"
push stack-top
expect_passed stack-top
expect_no_out stack-top 'lower note'
git -C "$repo" checkout -q -B stack-top-dirty stack-base
put s3.sh '#!/usr/bin/env bash\n# upper note\n'
commit_all "upper branch, comment"
push stack-top-dirty
expect_refused stack-top-dirty
expect_out stack-top-dirty 'adds 1 comment line(s)'
expect_out stack-top-dirty 's3.sh:2: # upper note'
expect_no_out stack-top-dirty 'lower note'

start stack-then-main
put s4.sh '#!/usr/bin/env bash\n# stacked lower note\necho s4\n'
commit_all "lower branch, comment acknowledged"
NO_COMMENTS_ACK=1 push stack-then-main-base
git -C "$repo" branch -q -f stack-then-main-base HEAD
git -C "$repo" checkout -q -B stack-then-main-top stack-then-main-base
put s5.sh '#!/usr/bin/env bash\necho s5\n'
commit_all "upper branch, clean"
advance_main seven
git -C "$repo" fetch -q origin
git -C "$repo" merge -q --no-edit origin/main
push stack-then-main-top
expect_passed stack-then-main-top
expect_no_out stack-then-main-top 'stacked lower note'
expect_no_out stack-then-main-top 'merged elsewhere'

conflicting_tips() {
    local name=$1 resolved=$2
    git -C "$repo" fetch -q origin
    git -C "$repo" checkout -q -B "$name-base" origin/main
    put "$name.sh" '#!/usr/bin/env bash\necho stack\n'
    commit_all "stack side of $name"
    push "$name-base"
    git -C "$mainline" checkout -q main
    git -C "$mainline" pull -q --ff-only origin main
    printf '#!/usr/bin/env bash\necho main\n' > "$mainline/$name.sh"
    git -C "$mainline" add -A
    git -C "$mainline" commit -qm "main side of $name"
    git -C "$mainline" push -q origin main
    git -C "$repo" fetch -q origin
    git -C "$repo" checkout -q -B "$name" "$name-base"
    if git -C "$repo" merge -q --no-edit origin/main >/dev/null 2>&1; then
        fail "$name: the merge did not conflict"
    fi
    put "$name.sh" "$resolved"
    commit_all "resolve $name by hand"
    push "$name"
}

conflicting_tips conflict-dirty '#!/usr/bin/env bash\n# resolved note\necho both\n'
expect_refused conflict-dirty
expect_out conflict-dirty 'adds 1 comment line(s)'
expect_out conflict-dirty 'conflict-dirty.sh:2: # resolved note'
expect_no_out conflict-dirty 'warning'

conflicting_tips conflict-clean '#!/usr/bin/env bash\necho both\n'
expect_passed conflict-clean
expect_no_out conflict-clean 'warning'
expect_no_out conflict-clean 'comment line(s)'

start already-on-remote
git -C "$repo" fetch -q origin
set +e
out="$(git -C "$repo" push origin "origin/main:refs/heads/already-on-remote" 2>&1)"
rc=$?
set -e
expect_passed already-on-remote
expect_no_out already-on-remote 'comment line(s)'

printf 'no-comments: %s assertions passed\n' "$assertions"
