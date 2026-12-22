# Notes for agents working in this repo

Read `README.md`, then `docs/README.md`. Then read
`docs/reference/agent-rules.md`. It holds the workspace layout and the
rules for any change that every home repo shares. project-template owns
that file, so edit it only there.

## Rules for this repo

- The repo is public. Keep private host names, paths, tokens, and the
  private work repo's name out of every file.
- `src/service/events.ts` mirrors the run event schema in
  `mzt-tang-athena/contracts`, per ADR 0004. Change both on the same day.
- `playwright` is the product runtime. The template's `.playwright-version`
  names the one Playwright every home repo pins, so the repos share one
  browser build. `make sync-template` moves the pin; then run `npm ci`.
  `scripts/worktree-setup.sh` refuses a runner that differs, and installs
  the browser it wants on a miss. Never pin Playwright by hand.
- An eval scenario stays local and needs no network. Its page holds no
  personal data.
