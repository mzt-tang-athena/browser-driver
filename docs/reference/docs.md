# Docs convention

Every home repo lays out its docs the same way. project-template owns this
file and `make sync-template` copies it, so never edit it in a repo. The
reasoning is in the template's ADR `20261222-docs-convention`.

Each doc has one mode, as in the Diataxis split that pstack's
`technical-writing` skill teaches. A how-to guide gives steps to a goal. A
reference page gives facts for lookup. An ADR explains a decision and why.
The README is the short tutorial: what the project is, and how to start.

## README.md

`README.md` holds at most 150 lines. It has one `#` title and these `##`
sections, in this order, and no others:

| Section | Holds |
| --- | --- |
| Title | One paragraph: what the project is and who it serves |
| `Status` | One or two lines on where the project stands |
| `Quick start` | How to set up and run it |
| `Develop` | How to test and run the gate, in short, with a link to `docs/guides/toolchain.md` |
| `Docs` | A link to `docs/README.md`, and a line on what it holds |

A section may use `###` headings inside it. The README holds no ticket
lists, no hand-written ADR numbers, no file inventories, and no dated
history.

## docs/

| Path | Holds |
| --- | --- |
| `docs/README.md` | The index. It links every doc. |
| `docs/adr/` | The decision record. The rules are rule 2 in [the agent rules](agent-rules.md). |
| `docs/guides/` | How-to guides and runbooks: release, deploy, install. |
| `docs/reference/` | Facts for lookup: architecture, feature maps, data model, config. |
| `docs/roadmap.md` | Themes and direction only. |
| `docs/history/` | Retired docs, kept for the record. |

`docs/README.md` links each doc by a relative link. It links `docs/adr/`
as one folder link, not each ADR.

## The roadmap

`docs/roadmap.md` names the themes the project works toward. A theme may
link a few ticket ids. It holds no dates, no commit hashes, and no done
list.

- The order of work lives in each ticket's `depends`.
- Shipped work lives in `tickets/done/` and in any changelog.

## The check

`scripts/check-doc-layout.sh` checks a repo against this page. `make lint`
runs it. It reports each problem as `path:line: message` and exits 1 when
it finds one:

- `README.md` is over 150 lines.
- `README.md` has no title, no paragraph under the title, a missing or
  extra section, or a section out of order.
- The `Docs` section does not link `docs/README.md`.
- `docs/README.md` is missing, or does not link a doc or `docs/adr/`.
- A relative link in `README.md` or `docs/` points to a missing file or a
  missing heading.

The check skips links inside fenced code blocks and single-backtick code
spans. It skips links with a scheme such as `https:`, and footnotes. It
needs no network. It runs on macOS bash 3.2 and on Linux.

A repo that has not restructured its docs yet sets
`CHECK_DOC_LAYOUT_FLAGS = --warn` in its `Makefile`. The check then prints
the same problems and exits 0. Delete that line once you fix the problems.
