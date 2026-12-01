SHELL       := /usr/bin/env bash
.SHELLFLAGS := -eu -o pipefail -c
UV ?= uv
COMPOSE := docker compose -f docker/docker-compose.yml
OPA_PORT ?= 8181

.DEFAULT_GOAL := help

.PHONY: help
help: ## List targets
	@grep -E '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) \
	  | awk -F':.*?## ' '{printf "  %-18s %s\n", $$1, $$2}'

.PHONY: sync
sync: ## Create or refresh .venv from uv.lock
	$(UV) sync --locked

.PHONY: hooks
hooks: ## Install the git pre-commit hook
	$(UV) run pre-commit install

.PHONY: check
check: ## ruff, format, import contracts and mypy via pre-commit
	$(UV) run pre-commit run --all-files

.PHONY: format
format: ## Auto-fix ruff findings and formatting
	$(UV) run ruff check --fix src tests
	$(UV) run ruff format src tests

.PHONY: audit
audit: ## pip-audit the locked dev environment
	$(UV) run pip-audit --skip-editable

.PHONY: test-unit
test-unit: ## Unit tests only (no Docker)
	$(UV) run pytest tests/unit

.PHONY: test-integration
test-integration: ## Against a real OPA; set POLICY_TEST_OPA_URL to reuse `make up`, else testcontainers starts it
	$(UV) run pytest tests/integration -m integration

.PHONY: test
test: ## Unit and integration tests
	$(UV) run pytest tests/unit tests/integration

.PHONY: coverage
coverage: ## Unit and integration tests with coverage report
	$(UV) run pytest tests/unit tests/integration --cov=rucio_opa_v1_policy --cov-report=term-missing --cov-report=xml

.PHONY: up
up: ## Start OPA with the contract policy (POLICY_TEST_OPA_URL=http://localhost:$(OPA_PORT))
	OPA_PORT=$(OPA_PORT) $(COMPOSE) up -d --wait

.PHONY: down
down: ## Stop OPA
	$(COMPOSE) down -v

.PHONY: build
build: ## Wheel and sdist into dist/
	$(UV) build

# ── OPA policy (Rego) ───────────────────────────────────────────────────────
OPA_DIR := policy
# opa-ri-scale ODRL evaluator, vendored by commit (its own bundle is private
# and carries central ODRL data)
OPA_RI_SCALE_REPO ?= https://github.com/RI-SCALE/opa-ri-scale.git
OPA_RI_SCALE_REF  ?= 47909c2585cc72c3bf6c679224078f446cdfd4e2
OPA_RI_SCALE_DIR  := $(OPA_DIR)/vendor/opa-ri-scale

.PHONY: require-opa
require-opa:
	@command -v opa >/dev/null || { echo "opa not on PATH — see https://www.openpolicyagent.org/docs#1-download-opa"; exit 1; }

.PHONY: vendor-opa-ri-scale
vendor-opa-ri-scale: require-opa ## Re-vendor opa-ri-scale's ODRL evaluator at OPA_RI_SCALE_REF
	tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; \
	git init -q "$$tmp"; \
	git -C "$$tmp" fetch -q --depth 1 $(OPA_RI_SCALE_REPO) $(OPA_RI_SCALE_REF); \
	git -C "$$tmp" -c advice.detachedHead=false checkout -q FETCH_HEAD; \
	rm -rf $(OPA_RI_SCALE_DIR)/dep; mkdir -p $(OPA_RI_SCALE_DIR); \
	cp -r "$$tmp"/OPA/src/dep $(OPA_RI_SCALE_DIR)/dep; \
	rm -f $(OPA_RI_SCALE_DIR)/dep/data.yaml $(OPA_RI_SCALE_DIR)/dep/demo.yaml
	$(MAKE) test-rego

.PHONY: test-rego
test-rego: require-opa ## Rego unit tests (authz with the vendored evaluator)
	opa test $(OPA_DIR) -v

.PHONY: fmt-rego
fmt-rego: require-opa ## Format own Rego files in place, then check strictly
	opa fmt -w $$(find $(OPA_DIR) -name '*.rego' -not -path '*/vendor/*')
	opa check --strict $(OPA_DIR)