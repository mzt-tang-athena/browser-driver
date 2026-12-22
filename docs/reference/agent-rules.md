# Agent rules

These rules hold in every home repo. Each repo's `AGENTS.md` links this
page and adds its own rules. project-template owns this file and
`make sync-template` copies it, so never edit it in a repo.

## Read first

Read `README.md`, then `docs/README.md`. The ADRs in `docs/adr/` are the
decision record. The tickets in `tickets/` are the work queue.

## Workspace layout

A project lives in its own folder under `~/code`, with the checkout in
`main/` and worktrees in `worktrees/<name>/`. Keep `main/` on the default
branch. Do parallel work in a worktree, never inside `main/`.

Run `scripts/worktree-setup.sh` after you create a worktree. It copies local
files, installs dependencies, and writes `.worktree.env` with this worktree's
port.

A fresh clone runs `make hooks` once. It points Git at `hooks/`, which rejects
agent co-author trailers.

## Rules for any change

0. Workflow: do not push to main. Work on a branch, open a PR, wait for
   CI, and squash-merge when green. Branch protection is not available on
   the free plan, so nothing enforces this rule.
1. All work starts as a ticket. Claim one by moving it to `tickets/doing/`
   and filling `assignee` in the same commit. The rules live in
   `tickets/README.md`.
2. Write an ADR the same day a decision carries a trade-off. A trade-off
   means an alternative existed, and a future agent could reopen it.
   Copy `docs/adr/adr-template.md` to `YYYYMMDD-short-title.md`. Record
   later changes as dated amendments at the bottom of the same file.
   Never rewrite the original decision. A legacy `NNNN` file keeps its
   name. A change with no real alternative only needs a commit.
3. Write docs in the ADR template's plain style. Use short sentences,
   active voice and plain words. Use no em dashes.
4. Keep the README to its sections and the docs index current. Put depth
   in `docs/` per `docs/README.md`. The convention is in
   [the docs reference](docs.md).
5. Never run sudo. Never commit secrets or tokens. A package token has
   the `read:packages` scope only. Never use `gh auth token` for npm.
6. Share code between projects as a versioned package from GitHub
   Packages. Ask for a range, such as `^0.2.0`. Do not copy files, and
   do not use a git submodule. The reasoning is ADR 0001 in
   `mzt-tang-athena/contracts`.
