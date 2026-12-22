#!/usr/bin/env bash
# Exercise check-doc-layout.sh against fixture repos, one broken rule at a time.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
checker="$here/check-doc-layout.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

assertions=0

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

for path in scripts/check-doc-layout.sh scripts/test-check-doc-layout.sh docs/guides/toolchain.md \
    docs/reference/agent-rules.md docs/reference/docs.md docs/reference/shared-files.md; do
    grep -qx "$path" "$here/template-files.txt" \
        || fail "template-files.txt does not list $path"
    assertions=$((assertions + 1))
done

shared="$here/../docs/reference/shared-files.md"
while IFS= read -r path; do
    path="${path%%#*}"
    [ -n "$path" ] || continue
    grep -qF "\`$path\`" "$shared" \
        || fail "docs/reference/shared-files.md does not name $path"
    assertions=$((assertions + 1))
done < "$here/template-files.txt"

run_check() {
    set +e
    out="$("$BASH" "$checker" "$@" 2>"$tmp/stderr")"
    code=$?
    set -e
    err="$(cat "$tmp/stderr")"
}

# pass_case <label> <fixture-root>
pass_case() {
    local label="$1" dir="$2"
    run_check "$dir"
    [ "$code" -eq 0 ] || fail "$label: expected exit 0, got $code; stderr: $err"
    case "$out" in
        'docs: ok ('*' files, '*' links)') ;;
        *) fail "$label: unexpected stdout: $out" ;;
    esac
    assertions=$((assertions + 1))
}

# fail_case <label> <fixture-root> <text stderr must hold>
fail_case() {
    local label="$1" dir="$2" want="$3"
    run_check "$dir"
    [ "$code" -eq 1 ] || fail "$label: expected exit 1, got $code; stderr: $err"
    case "$err" in
        *"$want"*) ;;
        *) fail "$label: stderr does not hold '$want': $err" ;;
    esac
    case "$err" in
        'docs: '*) ;;
        *) fail "$label: stderr missing the docs prefix: $err" ;;
    esac
    assertions=$((assertions + 1))
}

readme() {
    cat <<'EOF'
# demo

A demo repo for the docs check. It serves the test.

## Status

Active.

## Quick start

Run `make`. See [the toolchain guide](docs/guides/toolchain.md#set-up-a-token).

```sh
cat [broken](nowhere.md)
```

## Develop

Run `make ci`. Ignore `[code](nowhere.md)` and [the site](https://example.com/x.md).

## Docs

Start at [the docs index](docs/README.md).
EOF
}

fixture() {
    local dir="$tmp/$1"
    mkdir -p "$dir/docs/adr" "$dir/docs/guides" "$dir/docs/reference" "$dir/scripts"
    readme > "$dir/README.md"
    cat > "$dir/docs/README.md" <<'EOF'
# Docs

- [Toolchain](guides/toolchain.md)
- [Layout](reference/layout.md)
- [Spaced](<guides/my file.md>) and [again](guides/my%20file.md)
- [Decisions](adr/)
EOF
    printf '# Spaced\r\n\r\nBack to [the index](../README.md?plain=1).\r\n' > "$dir/docs/guides/my file.md"
    cat > "$dir/docs/guides/toolchain.md" <<'EOF'
# Toolchain

## Set up a token

See [the layout](../reference/layout.md#the-scripts-folder-1) and [scripts](../../scripts/).

## The gate

Jump to [the token](#set-up-a-token)[^1] or [the gate][gate]. Skip ``a `[x](nowhere.md)` b``.

[gate]: #the-gate
[^1]: See the layout.
EOF
    cat > "$dir/docs/reference/layout.md" <<'EOF'
# Layout

## The `scripts/` folder

## The scripts folder

## The scripts folder

Back to [the index](../README.md).
EOF
    printf '# A decision\n\nSee [the index](../README.md).\n' > "$dir/docs/adr/20261222-a-decision.md"
    printf '%s\n' "$dir"
}

dir="$(fixture clean)"
pass_case "a repo on the convention" "$dir"

pad_readme() {
    local file="$1" total="$2" n
    n="$(wc -l < "$file" | tr -d ' ')"
    while [ "$n" -lt "$total" ]; do
        printf 'Run `make ci`.\n' >> "$file"
        n=$((n + 1))
    done
}

dir="$(fixture at-budget)"
pad_readme "$dir/README.md" 150
pass_case "a README at the budget" "$dir"

dir="$(fixture budget)"
pad_readme "$dir/README.md" 151
fail_case "a README over the budget" "$dir" "README.md: 151 lines; the budget is 150"

dir="$(fixture budget-in-code)"
printf '\n```sh\n' >> "$dir/README.md"
pad_readme "$dir/README.md" 150
printf '```\n' >> "$dir/README.md"
fail_case "a README over the budget inside a code block" "$dir" "README.md: 151 lines; the budget is 150"

dir="$(fixture missing-section)"
readme | sed '/^## Develop$/,/^Run `make ci`/d' > "$dir/README.md"
fail_case "a missing section" "$dir" 'README.md: no "Develop" section'

dir="$(fixture order)"
{
    readme | sed -n '1,8p'
    printf '## Develop\n\nRun it.\n\n## Quick start\n\nRun it.\n\n## Docs\n\n[index](docs/README.md)\n'
} > "$dir/README.md"
fail_case "sections out of order" "$dir" 'README.md:13: section "Quick start" is out of order'

dir="$(fixture extra-section)"
printf '\n## Plan\n\n1. Ship it.\n' >> "$dir/README.md"
fail_case "a section the convention does not name" "$dir" 'README.md:25: section "Plan" is not one of'

dir="$(fixture no-intro)"
readme | sed '3d' > "$dir/README.md"
fail_case "no paragraph under the title" "$dir" "README.md:1: no paragraph under the title"

dir="$(fixture docs-unlinked)"
readme | sed 's|Start at \[the docs index\](docs/README.md).|Read the docs.|' > "$dir/README.md"
fail_case "a Docs section with no index link" "$dir" "README.md: the Docs section does not link docs/README.md"

dir="$(fixture no-index)"
rm "$dir/docs/README.md"
fail_case "no docs index" "$dir" "docs/README.md: missing"

dir="$(fixture orphan)"
printf '# Orphan\n' > "$dir/docs/guides/orphan.md"
fail_case "a doc the index does not link" "$dir" "docs/guides/orphan.md: not linked from docs/README.md"

dir="$(fixture adr-unlinked)"
printf '# Docs\n\n- [Toolchain](guides/toolchain.md)\n- [Layout](reference/layout.md)\n' > "$dir/docs/README.md"
fail_case "an index without the ADR folder" "$dir" "docs/README.md: does not link the docs/adr/ folder"

dir="$(fixture broken-link)"
printf '\nSee [the runbook](runbook.md).\n' >> "$dir/docs/guides/toolchain.md"
fail_case "a broken relative link" "$dir" "docs/guides/toolchain.md:14: link runbook.md points to docs/guides/runbook.md, which does not exist"

dir="$(fixture broken-anchor)"
printf '\nSee [the gate](toolchain.md#the-gates).\n' >> "$dir/docs/guides/toolchain.md"
fail_case "a broken heading anchor" "$dir" "docs/guides/toolchain.md:14: link toolchain.md#the-gates: docs/guides/toolchain.md has no heading #the-gates"

dir="$(fixture broken-readme-anchor)"
printf '\nSee [the start](#quick-starts).\n' >> "$dir/README.md"
fail_case "a broken anchor in the README" "$dir" "README.md:25: link #quick-starts: README.md has no heading #quick-starts"

dir="$(fixture broken-reference)"
printf '\n[runbook]: ../runbook.md\n' >> "$dir/docs/guides/toolchain.md"
fail_case "a broken reference definition" "$dir" "docs/guides/toolchain.md:14: link ../runbook.md points to docs/runbook.md"

dir="$(fixture nested-fence)"
printf '\n~~~md\n```sh\n~~~\n\nSee [gone](gone.md).\n' >> "$dir/docs/reference/layout.md"
fail_case "a link after a tilde fence that holds a backtick fence" "$dir" "docs/reference/layout.md:15: link gone.md points to docs/reference/gone.md"

dir="$(fixture escape)"
printf '\nSee [home](../../../../outside.md).\n' >> "$dir/docs/reference/layout.md"
fail_case "a link out of the repo" "$dir" "points outside the repo"

dir="$(fixture warn)"
printf '# Orphan\n' > "$dir/docs/guides/orphan.md"
run_check --warn "$dir"
[ "$code" -eq 0 ] || fail "warn: expected exit 0, got $code; stderr: $err"
case "$err" in
    *"docs/guides/orphan.md: not linked from docs/README.md"*"1 problems; warn only"*) ;;
    *) fail "warn: stderr does not name the problem and the count: $err" ;;
esac
assertions=$((assertions + 1))

printf 'check-doc-layout: %s assertions passed\n' "$assertions"
