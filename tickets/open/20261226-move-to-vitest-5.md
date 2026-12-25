---
title: Move to vitest 5
created: 2026-12-26
priority: high
assignee:
pr:
depends: []
---

## Spec

The repo pins vitest 3.2.7. Six Dependabot alerts sit on it and its
tree, two of them critical in `tinypool`. No vitest 3 release closes
them. PR #24 moves `vitest` to `^5.1.2`, which drops `tinypool`.

Nothing broke on a local merge of #24 with main. `npm ci`,
`npm run typecheck`, `npm test` (14 files, 180 tests) and
`npm run eval` all passed on Node 22.22.2. The 3 to 4 and 4 to 5
migration guides list no change that this config or these tests use.

This is a small follow-up. Read the two migration guides against
`vitest.config.ts` and `tests/`, run the full gate on #24 brought up to
main, and hand #24 to the merger. Check that `clearMocks`, which now
defaults to true, changes what no test asserts.

PRs #25 and #26 are closed in favour of #24.

## Acceptance

- [ ] `scripts/gate.sh full` passes on #24 at a head that holds main.
- [ ] `npm ls vitest` reads 5.x and `npm ls tinypool` finds nothing.
- [ ] The vite, vitest, `@vitest/mocker` and `tinypool` alerts are
      closed.

## Outcome

