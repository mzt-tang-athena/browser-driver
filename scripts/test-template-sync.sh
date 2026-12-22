#!/usr/bin/env bash
# Exercise sync-template.sh against a fixture template and a repo behind it.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
sync="$here/sync-template.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

assertions=0

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

pass() {
    assertions=$((assertions + 1))
}

# The real list must carry the files this mechanism needs to keep itself
# honest. A new shared file that nobody lists is invisible to the check.
for path in scripts/sync-template.sh scripts/template-files.txt template.mk; do
    grep -qx "$path" "$here/template-files.txt" \
        || fail "template-files.txt does not list $path"
    pass
done

template="$tmp/template"
repo="$tmp/repo"
mkdir -p "$template/scripts" "$repo/scripts"

printf '#!/usr/bin/env bash\necho new\n' > "$template/scripts/a.sh"
printf '#!/usr/bin/env bash\necho b\n' > "$template/scripts/b.sh"
chmod +x "$template/scripts/a.sh" "$template/scripts/b.sh"
printf 'lint: check-a\n\ncheck-a:\n\t@true\n' > "$template/template.mk"
mkdir -p "$template/hooks"
printf '#!/usr/bin/env bash\necho hook\n' > "$template/hooks/pre-push"
chmod +x "$template/hooks/pre-push"
printf 'plain\n' > "$template/scripts/data.txt"
printf 'scripts/a.sh\nscripts/b.sh\nhooks/pre-push\nscripts/data.txt\ntemplate.mk\n' \
    > "$template/scripts/template-files.txt"
printf '#!/usr/bin/env bash\necho old\n' > "$repo/scripts/a.sh"
printf 'lint:\n\t@true\n\ncheck-a:\n\t@true\n' > "$repo/Makefile"

git -C "$template" init -q .
git -C "$template" add -A
git -C "$template" -c user.email=t@example.com -c user.name=t commit -qm init

run() {
    set +e
    out="$(TEMPLATE_DIR="$template" "$sync" "$@" --repo "$repo" 2>&1)"
    code=$?
    set -e
}

# A dry run reports both kinds of drift and writes nothing.
run --dry-run
[ "$code" -eq 0 ] || fail "dry run: expected exit 0, got $code: $out"
pass
case "$out" in
    *'differs  scripts/a.sh'*) pass ;;
    *) fail "dry run: did not name scripts/a.sh: $out" ;;
esac
case "$out" in
    *'missing  scripts/b.sh'*) pass ;;
    *) fail "dry run: did not name scripts/b.sh: $out" ;;
esac
case "$out" in
    *'1 differ, 4 missing, 0 mode fixed, 0 match'*) pass ;;
    *) fail "dry run: wrong counts: $out" ;;
esac
case "$out" in
    *'make sync-template'*) pass ;;
    *) fail "dry run: did not name the fix: $out" ;;
esac
case "$out" in
    *'include template.mk'*) pass ;;
    *) fail "dry run: did not warn about the missing include: $out" ;;
esac
[ ! -e "$repo/scripts/b.sh" ] || fail "dry run: created scripts/b.sh"
pass
[ "$(cat "$repo/scripts/a.sh")" = '#!/usr/bin/env bash
echo old' ] || fail "dry run: changed scripts/a.sh"
pass

# A real run copies the bytes and the exec bit.
run
[ "$code" -eq 0 ] || fail "sync: expected exit 0, got $code: $out"
pass
cmp -s "$template/scripts/a.sh" "$repo/scripts/a.sh" || fail "sync: scripts/a.sh still differs"
pass
cmp -s "$template/scripts/b.sh" "$repo/scripts/b.sh" || fail "sync: scripts/b.sh not copied"
pass
[ -x "$repo/scripts/b.sh" ] || fail "sync: scripts/b.sh is not executable"
pass
[ -x "$repo/hooks/pre-push" ] || fail "sync: hooks/pre-push is not executable"
pass
[ ! -x "$repo/scripts/data.txt" ] || fail "sync: scripts/data.txt got the exec bit"
pass
cmp -s "$template/template.mk" "$repo/template.mk" || fail "sync: template.mk not copied"
pass
case "$out" in
    *'4 added, 1 updated, 0 mode fixed, 0 unchanged'*) pass ;;
    *) fail "sync: wrong counts: $out" ;;
esac
case "$out" in
    *'also defines check-a'*) pass ;;
    *) fail "sync: did not warn about the duplicate target: $out" ;;
esac

# A second run changes nothing.
run
[ "$code" -eq 0 ] || fail "resync: expected exit 0, got $code: $out"
pass
case "$out" in
    *'0 added, 0 updated, 0 mode fixed, 5 unchanged'*) pass ;;
    *) fail "resync: wrong counts: $out" ;;
esac
case "$out" in
    *'differs'*|*'missing'*) fail "resync: still reports drift: $out" ;;
    *) pass ;;
esac
case "$out" in
    *'also defines check-a'*) pass ;;
    *) fail "resync: lost the duplicate target warning: $out" ;;
esac

# Bytes that match but a mode that drifted is a repair, not a match. A hook
# at mode 600 is ignored by git in silence, so a second sync must fix it.
chmod 600 "$repo/hooks/pre-push"
run --dry-run
[ "$code" -eq 0 ] || fail "mode dry run: expected exit 0, got $code: $out"
pass
case "$out" in
    *'mode     hooks/pre-push (not executable -> executable)'*) pass ;;
    *) fail "mode dry run: did not name the mode: $out" ;;
esac
case "$out" in
    *'0 differ, 0 missing, 1 mode fixed, 4 match'*) pass ;;
    *) fail "mode dry run: wrong counts: $out" ;;
esac
[ "$(stat -c %a "$repo/hooks/pre-push")" = 600 ] \
    || fail "mode dry run: repaired the mode"
pass
run
[ "$code" -eq 0 ] || fail "mode sync: expected exit 0, got $code: $out"
pass
case "$out" in
    *'0 added, 0 updated, 1 mode fixed, 4 unchanged'*) pass ;;
    *) fail "mode sync: wrong counts: $out" ;;
esac
[ -x "$repo/hooks/pre-push" ] \
    || fail "mode sync: left the mode at $(stat -c %a "$repo/hooks/pre-push")"
pass
run
case "$out" in
    *'0 added, 0 updated, 0 mode fixed, 5 unchanged'*) pass ;;
    *) fail "mode resync: repaired the same file twice: $out" ;;
esac

# Git tracks only the exec bit. A checkout made under umask 002 reads 775 and
# 664, and a checkout under umask 022 reads 755 and 644. Neither is drift.
# Only a copy whose exec state differs from the template is, and a repair
# changes the exec bits and leaves the umask-derived group bits alone.
mode_of() { stat -c %a "$1"; }
want_mode() { printf '%o' $(( $1 & ~0$2 )); }
orig_repo="$repo"
for um in 022 002; do
    repo="$tmp/checkout-$um"
    (umask "$um"; git clone -q "$template" "$repo")
    exec_mode="$(want_mode 0777 "$um")"
    plain_mode="$(want_mode 0666 "$um")"
    [ "$(mode_of "$repo/hooks/pre-push")" = "$exec_mode" ] \
        || fail "umask $um: fixture is not at $exec_mode"
    pass

    run --dry-run
    [ "$code" -eq 0 ] || fail "umask $um dry run: expected exit 0, got $code: $out"
    pass
    case "$out" in
        *'0 differ, 0 missing, 0 mode fixed, 5 match'*) pass ;;
        *) fail "umask $um dry run: reported mode drift on a clean checkout: $out" ;;
    esac
    case "$out" in
        *'mode     '*) fail "umask $um dry run: printed a mode line: $out" ;;
        *) pass ;;
    esac
    run
    case "$out" in
        *'0 added, 0 updated, 0 mode fixed, 5 unchanged'*) pass ;;
        *) fail "umask $um sync: changed a clean checkout: $out" ;;
    esac
    [ "$(mode_of "$repo/hooks/pre-push")" = "$exec_mode" ] \
        || fail "umask $um sync: rewrote the mode of a clean checkout"
    pass
    [ "$(mode_of "$repo/scripts/data.txt")" = "$plain_mode" ] \
        || fail "umask $um sync: rewrote the mode of a plain file"
    pass

    chmod 700 "$repo/hooks/pre-push"
    run --dry-run
    case "$out" in
        *'0 mode fixed'*) pass ;;
        *) fail "umask $um: owner-only exec counted as drift: $out" ;;
    esac
    chmod "$exec_mode" "$repo/hooks/pre-push"

    chmod a-x "$repo/hooks/pre-push"
    run --dry-run
    case "$out" in
        *'mode     hooks/pre-push (not executable -> executable)'*) pass ;;
        *) fail "umask $um dry run: missed a lost exec bit: $out" ;;
    esac
    case "$out" in
        *'0 differ, 0 missing, 1 mode fixed, 4 match'*) pass ;;
        *) fail "umask $um dry run: wrong counts for a lost exec bit: $out" ;;
    esac
    [ ! -x "$repo/hooks/pre-push" ] || fail "umask $um dry run: repaired the mode"
    pass
    run
    case "$out" in
        *'0 added, 0 updated, 1 mode fixed, 4 unchanged'*) pass ;;
        *) fail "umask $um sync: wrong counts for a lost exec bit: $out" ;;
    esac
    [ "$(mode_of "$repo/hooks/pre-push")" = "$exec_mode" ] \
        || fail "umask $um sync: left $(mode_of "$repo/hooks/pre-push"), want $exec_mode"
    pass

    chmod a+x "$repo/scripts/data.txt"
    run --dry-run
    case "$out" in
        *'mode     scripts/data.txt (executable -> not executable)'*) pass ;;
        *) fail "umask $um dry run: missed a stray exec bit: $out" ;;
    esac
    [ -x "$repo/scripts/data.txt" ] || fail "umask $um dry run: repaired the mode"
    pass
    run
    case "$out" in
        *'0 added, 0 updated, 1 mode fixed, 4 unchanged'*) pass ;;
        *) fail "umask $um sync: wrong counts for a stray exec bit: $out" ;;
    esac
    [ "$(mode_of "$repo/scripts/data.txt")" = "$plain_mode" ] \
        || fail "umask $um sync: left $(mode_of "$repo/scripts/data.txt"), want $plain_mode"
    pass
    run
    case "$out" in
        *'0 mode fixed'*) pass ;;
        *) fail "umask $um resync: repaired the same file twice: $out" ;;
    esac
done
repo="$orig_repo"

# The real template.mk adds prerequisites to lint but owns no lint recipe, so
# a repo's own lint recipe draws no warning. A tab-led continuation line would
# read as a recipe.
real_template="$tmp/real-template"
real_repo="$tmp/real-repo"
mkdir -p "$real_template/scripts" "$real_repo"
cp "$here/../template.mk" "$real_template/template.mk"
cp "$here/../template.mk" "$real_repo/template.mk"
printf 'template.mk\n' > "$real_template/scripts/template-files.txt"
git -C "$real_template" init -q .
git -C "$real_template" add -A
git -C "$real_template" -c user.email=t@example.com -c user.name=t commit -qm real
printf 'include template.mk\n\nlint:\n\t@true\n' > "$real_repo/Makefile"
set +e
out="$(TEMPLATE_DIR="$real_template" "$sync" --dry-run --repo "$real_repo" 2>&1)"
code=$?
set -e
[ "$code" -eq 0 ] || fail "real template.mk: expected exit 0, got $code: $out"
case "$out" in
    *'also defines'*) fail "real template.mk: a repo lint recipe drew a warning: $out" ;;
    *) pass ;;
esac

# A path the template lacks must not empty the repo's copy.
printf 'scripts/a.sh\nscripts/b.sh\nscripts/gone.sh\ntemplate.mk\n' \
    > "$template/scripts/template-files.txt"
printf 'keep me\n' > "$repo/scripts/gone.sh"
git -C "$template" add -A
git -C "$template" -c user.email=t@example.com -c user.name=t commit -qm gone
run
[ "$code" -ne 0 ] || fail "bad list: expected a non-zero exit, got $code: $out"
pass
[ -s "$repo/scripts/gone.sh" ] || fail "bad list: emptied scripts/gone.sh"
pass
case "$out" in
    *'not in the template'*) pass ;;
    *) fail "bad list: did not report the missing path: $out" ;;
esac

# A symlink in the template has no exec state to compare. It must not abort
# the sync under set -e, on the copy or on the next compare.
ln -s a.sh "$template/scripts/link"
printf 'scripts/a.sh\nscripts/link\ntemplate.mk\n' > "$template/scripts/template-files.txt"
git -C "$template" add -A
git -C "$template" -c user.email=t@example.com -c user.name=t commit -qm link
run
[ "$code" -eq 0 ] || fail "symlink: expected exit 0, got $code: $out"
pass
[ -e "$repo/scripts/link" ] || fail "symlink: did not copy scripts/link"
pass
case "$out" in
    *'0 mode fixed'*) pass ;;
    *) fail "symlink: summary missing or wrong: $out" ;;
esac
run
[ "$code" -eq 0 ] || fail "symlink resync: expected exit 0, got $code: $out"
pass
case "$out" in
    *'0 added, 0 updated, 0 mode fixed, 3 unchanged'*) pass ;;
    *) fail "symlink resync: wrong counts: $out" ;;
esac

# An unreachable template is a skip, not a failure of the gate.
set +e
out="$(env -u TEMPLATE_DIR XDG_CACHE_HOME="$tmp/cache" TEMPLATE_URL="$tmp/nowhere" \
    "$sync" --dry-run --repo "$repo" 2>&1)"
code=$?
set -e
[ "$code" -eq 0 ] || fail "offline: expected exit 0, got $code: $out"
pass
case "$out" in
    *'skipped (cannot reach'*) pass ;;
    *) fail "offline: did not skip: $out" ;;
esac

# A clone that connects and then stalls must hit the bound, print the skip
# line, and leave no partial cache behind. The SSH connect timeout covers
# none of this, so the fetch needs its own wall clock bound.
hang="$tmp/hang"
mkdir -p "$hang/bin"
cat > "$hang/bin/git" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = clone ]; then
    mkdir -p "\${@: -1}"
    exec sleep 30
fi
if [ "\${1:-}" = fetch ] || [ "\${2:-}" = fetch ] || [ "\${3:-}" = fetch ]; then
    exec sleep 30
fi
exec "$(command -v git)" "\$@"
EOF
chmod +x "$hang/bin/git"
start="$(date +%s)"
set +e
out="$(env -u TEMPLATE_DIR PATH="$hang/bin:$PATH" XDG_CACHE_HOME="$tmp/hang-cache" \
    TEMPLATE_URL="$tmp/nowhere" TEMPLATE_TIMEOUT=1 "$sync" --dry-run --repo "$repo" 2>&1)"
code=$?
set -e
elapsed=$(( $(date +%s) - start ))
[ "$code" -eq 0 ] || fail "stall: expected exit 0, got $code: $out"
pass
case "$out" in
    *'skipped (cannot reach'*) pass ;;
    *) fail "stall: did not skip: $out" ;;
esac
[ "$elapsed" -lt 10 ] || fail "stall: took ${elapsed}s; the fetch is unbounded"
pass
[ ! -e "$tmp/hang-cache/template-sync/project-template.git" ] \
    || fail "stall: left a partial cache behind"
pass

printf 'template sync: %s assertions passed\n' "$assertions"
