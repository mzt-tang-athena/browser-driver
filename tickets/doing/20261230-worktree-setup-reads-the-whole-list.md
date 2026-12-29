---
title: Worktree setup stops dying without a message
created: 2026-12-30
priority: normal
assignee: work-laptop
pr:
depends: []
---

## Spec

`scripts/worktree-setup.sh` can exit 141 with no output. It reads the main
checkout path with `git worktree list --porcelain` piped to an `awk` that
exits on the first line. On a long list git is still writing, gets SIGPIPE,
and `pipefail` ends the script. The same `awk` also cuts a path at its
first space. mzt-tang-athena/project-template#43 fixed the template's copy.

## Acceptance

- [ ] setup reads every line of a long worktree list
- [ ] setup keeps a space in the main checkout path
- [ ] a test fails every time on the old line and passes on the new one
- [ ] CI runs the test

## Outcome

(filled in before moving to done/)
