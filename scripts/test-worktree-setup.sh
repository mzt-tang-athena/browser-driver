#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

main="$tmp/main checkout"
lane="$tmp/lane"
mkdir -p "$main" "$lane/node_modules" "$tmp/bin" "$tmp/git-dir" "$tmp/common-dir"
echo from-main > "$main/local.conf"
echo local.conf > "$lane/.worktreeinclude"

mkdir -p "$lane/node_modules/.bin" "$tmp/browser"
echo 1.0.0 > "$lane/.playwright-version"
touch "$tmp/browser/INSTALLATION_COMPLETE"
cat > "$lane/node_modules/.bin/playwright" <<STUB
#!/usr/bin/env bash
case "\$*" in
    "--version") echo "Version 1.0.0" ;;
    "install chromium --dry-run") echo "  Install location:    $tmp/browser" ;;
    *) echo "unexpected playwright \$*" >&2; exit 2 ;;
esac
STUB
chmod +x "$lane/node_modules/.bin/playwright"

{
    printf 'worktree %s\n' "$main"
    for i in $(seq 1 4000); do
        printf 'worktree %s/lanes/%s\nHEAD 0000000000000000000000000000000000000000\ndetached\n\n' "$tmp" "$i"
    done
} > "$tmp/listing"
[ "$(wc -c < "$tmp/listing")" -gt 262144 ] || fail "the listing fits a pipe buffer"

cat > "$tmp/bin/git" <<STUB
#!/usr/bin/env bash
case "\$*" in
    "rev-parse --git-dir") echo "$tmp/git-dir" ;;
    "rev-parse --git-common-dir") echo "$tmp/common-dir" ;;
    "worktree list --porcelain") exec cat "$tmp/listing" ;;
    "config --local core.hooksPath hooks") ;;
    *) echo "unexpected git \$*" >&2; exit 2 ;;
esac
STUB
chmod +x "$tmp/bin/git"

rc=0
out="$(cd "$lane" && PATH="$tmp/bin:$PATH" bash "$here/worktree-setup.sh" 2>&1)" || rc=$?

[ "$rc" -eq 0 ] || fail "setup exited $rc: $out"
grep -qxF "MAIN_PATH=$main" "$lane/.worktree.env" ||
    fail "the main checkout path was not read whole: $(cat "$lane/.worktree.env")"
grep -qxF from-main "$lane/local.conf" || fail "the listed file was not copied from the main checkout"

echo "test-worktree-setup: ok"
