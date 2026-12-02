# OPA policy (Rego): vendoring, tests, formatting, bundle.
# Included from the Makefile.

OPA_DIR := policy

# opa-ri-scale ODRL evaluator, vendored by commit (its own bundle is private
# and carries central ODRL data)
OPA_RI_SCALE_REPO ?= https://github.com/RI-SCALE/opa-ri-scale.git
OPA_RI_SCALE_REF  ?= 47909c2585cc72c3bf6c679224078f446cdfd4e2
OPA_RI_SCALE_DIR  := $(OPA_DIR)/vendor/opa-ri-scale

REGO_COVERAGE_MIN ?= 90   # own policies only; set just below the current value, then raise it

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

.PHONY: bundle
bundle: require-opa ## OPA bundle: authz policy and the vendored evaluator, into dist/authz-bundle.tar.gz (VERSION= sets its revision)
	tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; \
	cp $(OPA_DIR)/authz/authz.rego "$$tmp"/; \
	cp -r $(OPA_RI_SCALE_DIR)/dep "$$tmp"/dep; \
	echo '{"roots": ["vo/authz", "vo/policy", "dep"]}' > "$$tmp"/.manifest; \
	mkdir -p dist; out=$$(pwd)/dist/authz-bundle.tar.gz; \
	(cd "$$tmp" && opa build -b . --ignore '*_test.rego' $(if $(VERSION),--revision $(VERSION)) -o "$$out"); \
	tar -tzf "$$out" | grep -qx '/authz.rego' || { echo "bundle paths not relative to its root"; tar -tzf "$$out" | head; exit 1; }

.PHONY: coverage-rego
coverage-rego: require-opa ## Rego coverage of own policies (vendor and tests excluded) as Markdown; fails below REGO_COVERAGE_MIN
	@opa test $(OPA_DIR) --coverage --format=json > .rego-coverage.json
	@jq -r --argjson min $(REGO_COVERAGE_MIN) -f mk/rego-coverage.jq .rego-coverage.json
