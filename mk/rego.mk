# OPA policy (Rego): vendoring, tests, formatting, bundle.
# Included from the Makefile.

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

.PHONY: bundle
bundle: require-opa ## OPA bundle of the authz policy into dist/authz-bundle.tar.gz (VERSION= sets its revision)
	mkdir -p dist
	opa build -b $(OPA_DIR)/authz --ignore '*_test.rego' $(if $(VERSION),--revision $(VERSION)) -o dist/authz-bundle.tar.gz
