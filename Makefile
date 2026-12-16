# dx.client: the same commands as every DX repo (`make help`).
# `make setup` once, then `make dev` runs the app on this machine. To run the
# whole DX stack, in Docker or not, use infra.dx.

IMAGE ?= dx-client:local
RAWGRAPHS_DIR := ../rawgraphs-charts
# yarn link with a folder of this repo's own, so it doesn't re-point a link
# other checkouts on this machine rely on.
LINKS := $(CURDIR)/node_modules/.links

# `make audit` runs the scan that .github/workflows/security.yaml runs: with
# trivy if it's installed, otherwise with Trivy's image, pinned by digest.
TRIVY_IMAGE := ghcr.io/aquasecurity/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36
TRIVY := $(or $(shell command -v trivy),docker run --rm -v "$(CURDIR):/src:ro" -w /src -v trivy-cache:/root/.cache/trivy $(TRIVY_IMAGE))

.DEFAULT_GOAL := help
.PHONY: help setup charts dev build lint audit test node-version

help: ## List the commands
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "} {printf "  %-10s %s\n", $$1, $$2}'

setup: node-version ## Install dependencies, link ../rawgraphs-charts, create .env
	yarn install
	@$(MAKE) --no-print-directory charts
	@[ -f .env ] || { cp .env.example .env && echo "Created .env from .env.example"; }

charts: ## Rebuild ../rawgraphs-charts and link it in (after changing the charts)
	@[ -d $(RAWGRAPHS_DIR) ] || { echo "Clone rawgraphs-charts next to this repo first (make repos in infra.dx)." >&2; exit 1; }
	cd $(RAWGRAPHS_DIR) && yarn install && npx rollup -c
	rm -rf "$(LINKS)/@rawgraphs/rawgraphs-charts"
	cd $(RAWGRAPHS_DIR) && yarn link --link-folder "$(LINKS)"
	yarn link @rawgraphs/rawgraphs-charts --link-folder "$(LINKS)"

dev: ## Run the app on http://localhost:3000, reloading on changes
	@[ -f .env ] || { echo "No .env yet: run make setup." >&2; exit 1; }
	yarn dev

build: ## Build the Docker image, as CI does
	docker build -t $(IMAGE) .

lint: ## Check code style, as CI does
	yarn prettier src/app --check

audit: ## Check the lock files for known high and critical vulnerabilities, as CI does
	$(TRIVY) fs --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1 .

test: ## Run the Cypress tests (the app must be running)
	npx cypress run

node-version:
	@want="$$(cut -d. -f1 .nvmrc)"; have="$$(node --version 2>/dev/null | sed 's/^v//; s/\..*//')"; \
	[ "$$want" = "$$have" ] || echo "Note: this repo uses Node $$(cat .nvmrc) (.nvmrc) and you have $$(node --version 2>/dev/null || echo none). Run: nvm use"
