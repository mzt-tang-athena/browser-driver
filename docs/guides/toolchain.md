# Use the shared toolchain

Every home repo shares one toolchain from project-template. It holds the
prose lint, the gate, the template sync, the push hooks, and the docs
check. This guide covers the steps. project-template owns this file and
`make sync-template` copies it, so never edit it in a repo. What each
shared file does is in [the shared files reference](../reference/shared-files.md).

## Use Node 26

Use Node 26 in CI and locally. The Node line CI runs is the line the
project targets. Move CI and local installs to the next LTS line
together. The reasoning is ADR `docs/adr/20261221-packages-need-node-26.md`
in `mzt-tang-athena/contracts`.

## Set up the package token

The prose rules come from `@mzt-tang-athena/vale-rules` in GitHub
Packages. Organization members can read the package. The npm registry
still requires a token for any install.

Use a token with the `read:packages` scope only. Do not use
`gh auth token` for npm. That token can carry far more access than a
package read needs.

Put the token in your user npm config once per machine. The token then
stays out of the repo and out of shell history:

```sh
read -rsp 'read:packages token: ' TOKEN; echo
npm config set //npm.pkg.github.com/:_authToken "$TOKEN" --location=user
unset TOKEN
chmod 600 ~/.npmrc
```

CI needs no secret. Each job that installs the package adds
`packages: read` and writes the `GITHUB_TOKEN` that GitHub creates for the
run into its npm config. The token expires when the job ends. The repo
`.npmrc` holds no token line.

## Lint prose

Install Vale 3 once per machine, such as with `brew install vale`. CI
pins its version in `.github/workflows/ci.yml`.

Install the packages and sync the rules, then lint:

```sh
npm ci
npx vale-rules sync
make lint
```

`npx vale-rules sync` copies the shared pack into `.vale/styles/`. Run it
again after a package update. `scripts/sync-vale-packages.sh` runs
`vale sync` when the `Packages` line in `.vale.ini` changes, and skips it
otherwise. `make lint` runs both, so a version bump reaches a machine that
already synced.

`make lint-docs` runs Vale on the files in the `DOCS_MD` list from
`template.mk`: `README.md`, `AGENTS.md`, `tickets/README.md`, and every
`docs/**/*.md`. A repo adds its other prose files to its own
`lint-docs` line.

## Run the gate

Run the gate before you push:

```sh
scripts/gate.sh fast
scripts/gate.sh full
```

- `fast` runs `make lint`.
- `full` runs `make ci`, or `make lint` then `make check` when there is no
  `ci` target.
- With no mode, the gate picks one from the changed paths. Prose only
  means fast.

The gate writes a receipt keyed by the head commit, and posts a
`local-gate` commit status. Run `scripts/gate.sh --help` for every flag.
The reasoning is in the template's ADRs `20261118-local-gate` and
`20261126-gate-web-skip-and-prelude`.

## Take a template update

`make lint` runs `scripts/sync-template.sh --dry-run`. It names each
shared file that differs or is missing, and never fails the gate. To take
the update:

```sh
make sync-template
```

The sync copies the files in `scripts/template-files.txt`, byte for byte.
It also repairs a file mode that drifted, and names any `Makefile` block
that `template.mk` now owns. Delete those blocks from the `Makefile`.

The sync also moves each repo's Playwright pin. It reads
`.playwright-version` in the template and checks every tracked
`package.json` that lists `@playwright/test`, `playwright` or
`playwright-core` in its dependencies, dev dependencies or optional
dependencies. A dry run prints a `pin` line for each one that differs. A
sync moves `package.json` and `package-lock.json` through npm, and leaves
`node_modules` alone. Run `npm ci` after it. One version means one browser
build, so one repo's install never deletes the build another repo runs.

A repo whose `scripts/sync-template.sh` predates the pin needs two syncs.
The first copies the new script, and the second moves the pin.

## Turn on the hooks

Run `make hooks` once per clone. It points Git at `hooks/`:

- `hooks/commit-msg` rejects agent co-author trailers.
- `hooks/pre-push` refuses a push that adds a code comment line, then runs
  `hooks/pre-push.local` when the repo has one.

When a comment is deliberate, push with `NO_COMMENTS_ACK=1 git push`. Put
repo-specific push steps in `hooks/pre-push.local`, never in
`hooks/pre-push`.

## Check the docs

`make lint` runs `scripts/check-doc-layout.sh`. It checks the README
sections and line budget, the docs index, and every relative link. The
rules are in [the docs reference](../reference/docs.md). To run it alone:

```sh
make check-doc-layout
```

A template update can fail this check in a repo that has not restructured
its docs yet. Add `CHECK_DOC_LAYOUT_FLAGS = --warn` to the `Makefile`, and
follow the adoption steps in project-template's
`docs/guides/adopt-the-template.md`.
