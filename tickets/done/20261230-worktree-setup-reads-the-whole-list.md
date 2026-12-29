---
title: Worktree setup stops dying without a message
created: 2026-12-30
priority: normal
assignee: work-laptop
pr: 33
depends: []
---

## Spec

`scripts/worktree-setup.sh` can exit 141 with no output. It reads the main
checkout path with `git worktree list --porcelain` piped to an `awk` that
exits on the first line. On a long list git is still writing, gets SIGPIPE,
and `pipefail` ends the script. The same `awk` also cuts a path at its
first space. mzt-tang-athena/project-template#43 fixed the template's copy.

## Acceptance

- [x] setup reads every line of a long worktree list
- [x] setup keeps a space in the main checkout path
- [x] a test fails every time on the old line and passes on the new one
- [x] CI runs the test

## Outcome

`sed -n '1s/^worktree //p'` replaces the `awk`. It reads the whole list
and keeps the whole path. `scripts/test-worktree-setup.sh` puts a stub
`git` with a long list and a spaced main path in front of the script.
`make test-worktree-setup` runs it, from `make ci` and the CI workflow.

Nothing in this repo reads `MAIN_PATH` back from `.worktree.env`, so a
spaced path there breaks no reader.
