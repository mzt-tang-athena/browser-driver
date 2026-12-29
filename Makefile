include template.mk

.PHONY: lint lint-docs ci deps browsers ensure-vale sync-styles typecheck test eval hooks test-worktree-setup

lint: sync-styles lint-docs

lint-docs:
	vale $(DOCS_MD) evals/README.md

ci: check-secrets check-records check-doc-layout test-check-doc-layout test-check-records test-worktree-setup deps \
	browsers typecheck test eval ensure-vale sync-packages sync-styles lint-docs

deps:
	npm ci

browsers:
	npx playwright install chromium

typecheck:
	npm run typecheck

test:
	npm test

eval:
	npm run eval

ensure-vale:
	@command -v vale >/dev/null || { echo "vale is not installed; see docs/guides/toolchain.md"; exit 1; }
	@vale --version

sync-styles:
	npx vale-rules sync

hooks:
	@git config --local core.hooksPath hooks
	@echo "hooks: core.hooksPath set to hooks"

test-worktree-setup:
	@bash scripts/test-worktree-setup.sh
