# Notes for agents working in this repo

Read `README.md`, then `docs/README.md`. Then read
`docs/reference/agent-rules.md`. It holds the workspace layout and the
rules for any change that every home repo shares. project-template owns
that file, so edit it only there.

The ADRs in `docs/adr/` are the decision record. The tickets in
`tickets/` are the work queue.

## Rules for this repo

- The repo is public. Keep private host names, paths, tokens, and the
  private work repo's name out of every file.
- `src/service/events.ts` mirrors the run event schema in
  `mzt-tang-athena/contracts`, per ADR 0004. Change both on the same day.
- An eval scenario stays local and needs no network. Its page holds no
  personal data.
