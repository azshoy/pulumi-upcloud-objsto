PACK             := objsto
ORG              := azshoy
PROJECT          := github.com/$(ORG)/pulumi-upcloud-$(PACK)
PROVIDER_PATH    := provider
VERSION_PATH     := $(PROVIDER_PATH)/pkg/version.Version
CODEGEN          := pulumi-tfgen-$(PACK)
PROVIDER         := pulumi-resource-$(PACK)
TESTPARALLELISM  := 10
GOTESTARGS       := ""
TESTTAGS         ?= all
GO_TEST_EXEC     ?= go test
WORKING_DIR      := $(shell pwd)
PULUMI_PROVIDER_BUILD_PARALLELISM ?=
PULUMI_CONVERT   := 1
PULUMI_MISSING_DOCS_ERROR := false

# Override during CI or release: make [TARGET] PROVIDER_VERSION="0.1.0"
# Local builds use this fixed default.
PROVIDER_VERSION ?= 0.1.0-alpha.0+dev

# Guard against accidental "v" prefix (common mistake).
ifeq ($(shell echo $(PROVIDER_VERSION) | cut -c1),v)
$(error PROVIDER_VERSION should not start with a "v")
endif

# Strip debug info to reduce binary size.
LDFLAGS_STRIP_SYMBOLS  := -s -w
LDFLAGS_PROJ_VERSION   := -X $(PROJECT)/$(VERSION_PATH)=$(PROVIDER_VERSION)
LDFLAGS_UPSTREAM_VERSION :=
LDFLAGS_EXTRAS         :=
LDFLAGS                := $(LDFLAGS_PROJ_VERSION) $(LDFLAGS_UPSTREAM_VERSION) $(LDFLAGS_EXTRAS) $(LDFLAGS_STRIP_SYMBOLS)

# Create .make/ for sentinel files (ignored by git).
_ := $(shell mkdir -p .make bin .pulumi/bin)

# ---------------------------------------------------------------------------
# Top-level targets
# ---------------------------------------------------------------------------

build: .make/mise_install provider build_sdks install_sdks
build: | mise_env

development: build
only_build:  build

prepare_local_workspace: .make/mise_install
prepare_local_workspace: | mise_env

generate:     generate_sdks schema
generate_sdks: generate_dotnet generate_go generate_nodejs generate_python
build_sdks:   build_dotnet build_go build_nodejs build_python
install_sdks: install_dotnet_sdk install_go_sdk install_nodejs_sdk install_python_sdk

.PHONY: development only_build build generate generate_sdks build_sdks install_sdks mise_install mise_env

# ---------------------------------------------------------------------------
# Mise / tool management
# ---------------------------------------------------------------------------

mise_install: .make/mise_install | mise_env

mise_env:
	@mise env -q > /dev/null

.make/mise_install:
	@mise install -q
	@touch $@

# ---------------------------------------------------------------------------
# Help
# ---------------------------------------------------------------------------

help:
	@echo "Usage: make [target]"
	@echo ""
	@echo "Main Targets"
	@echo "  build (default)     Build the provider and all SDKs and install for testing"
	@echo "  generate            Generate all SDKs, documentation, and schema"
	@echo "  provider            Build the local provider binary"
	@echo "  lint<.fix>          Run the linter on the provider (& optionally fix)"
	@echo "  test_provider       Run the provider unit tests"
	@echo "  test                Run the example tests (must run 'build' first)"
	@echo "  clean               Clean up generated files"
	@echo ""
	@echo "More Precise Targets"
	@echo "  tfgen / schema      Run tfgen to regenerate schema.json"
	@echo "  generate_sdks       Generate all SDKs"
	@echo "  build_sdks          Build all SDKs"
	@echo "  install_sdks        Install all SDKs"
	@echo ""
	@echo "Language-Specific Targets"
	@echo "  generate_[language]    Generate SDK files"
	@echo "  build_[language]       Build the SDK"
	@echo "  install_[language]_sdk Install the SDK for testing"
	@echo ""
	@echo "  [language] = dotnet go nodejs python"
	@echo ""

.PHONY: help

# ---------------------------------------------------------------------------
# SDK generation and build
# ---------------------------------------------------------------------------

GEN_PULUMI_HOME := $(WORKING_DIR)/.pulumi
GEN_PULUMI_CONVERT_EXAMPLES_CACHE_DIR := $(GEN_PULUMI_HOME)/examples-cache
GEN_ENVS := PULUMI_HOME=$(GEN_PULUMI_HOME) \
            PULUMI_CONVERT_EXAMPLES_CACHE_DIR=$(GEN_PULUMI_CONVERT_EXAMPLES_CACHE_DIR) \
            PULUMI_CONVERT=$(PULUMI_CONVERT) \
            PULUMI_DISABLE_AUTOMATIC_PLUGIN_ACQUISITION=$(PULUMI_CONVERT)

# --- dotnet ---
generate_dotnet: .make/generate_dotnet
build_dotnet:    .make/build_dotnet

.make/generate_dotnet: .make/mise_install bin/$(CODEGEN)
.make/generate_dotnet: | mise_env
	$(GEN_ENVS) $(WORKING_DIR)/bin/$(CODEGEN) dotnet --out sdk/dotnet/
	cd sdk/dotnet/ && \
		printf "module fake_dotnet_module // Exclude this directory from Go tools\n\ngo 1.17\n" > go.mod && \
		echo "$(PROVIDER_VERSION)" > version.txt
	@touch $@

.make/build_dotnet: .make/generate_dotnet
	cd sdk/dotnet/ && dotnet build
	@touch $@

.PHONY: generate_dotnet build_dotnet

# --- go ---
generate_go: .make/generate_go
build_go:    .make/build_go

.make/generate_go: .make/mise_install bin/$(CODEGEN)
.make/generate_go: | mise_env
	$(GEN_ENVS) $(WORKING_DIR)/bin/$(CODEGEN) go --out sdk/go/
	@touch $@

.make/build_go: .make/generate_go
	cd sdk && go list "$$(grep -e "^module" go.mod | cut -d ' ' -f 2)/go/..." | xargs -I {} bash -c 'go build {} && go clean -i {}'
	@touch $@

.PHONY: generate_go build_go

# --- nodejs ---
generate_nodejs: .make/generate_nodejs
build_nodejs:    .make/build_nodejs

.make/generate_nodejs: .make/mise_install bin/$(CODEGEN)
.make/generate_nodejs: | mise_env
	$(GEN_ENVS) $(WORKING_DIR)/bin/$(CODEGEN) nodejs --out sdk/nodejs/
	printf "module fake_nodejs_module // Exclude this directory from Go tools\n\ngo 1.17\n" > sdk/nodejs/go.mod
	@touch $@

.make/build_nodejs: .make/generate_nodejs
	cd sdk/nodejs/ && \
		yarn install && \
		yarn run tsc && \
		cp ../../README.md ../../LICENSE package.json yarn.lock ./bin/
	@touch $@

.PHONY: generate_nodejs build_nodejs

# --- python ---
generate_python: .make/generate_python
build_python:    .make/build_python

.make/generate_python: .make/mise_install bin/$(CODEGEN)
.make/generate_python: | mise_env
	$(GEN_ENVS) $(WORKING_DIR)/bin/$(CODEGEN) python --out sdk/python/
	printf "module fake_python_module // Exclude this directory from Go tools\n\ngo 1.17\n" > sdk/python/go.mod
	cp README.md sdk/python/
	@touch $@

.make/build_python: .make/generate_python
	cd sdk/python/ && \
		rm -rf ./bin/ ../python.bin/ && cp -R . ../python.bin && mv ../python.bin ./bin && \
		rm ./bin/go.mod && \
		python3 -m venv venv && \
		./venv/bin/python -m pip install build==1.2.1 && \
		cd ./bin && \
		../venv/bin/python -m build .
	@touch $@

.PHONY: generate_python build_python

# ---------------------------------------------------------------------------
# Install SDKs
# ---------------------------------------------------------------------------

install_dotnet_sdk: .make/install_dotnet_sdk
.make/install_dotnet_sdk: .make/build_dotnet
	mkdir -p nuget
	find sdk/dotnet/bin -name '*.nupkg' -print -exec cp -p "{}" $(WORKING_DIR)/nuget \;
	if ! dotnet nuget list source | grep "$(WORKING_DIR)/nuget"; then \
		dotnet nuget add source "$(WORKING_DIR)/nuget" --name "$(WORKING_DIR)/nuget" \
	; fi
	@touch $@

install_go_sdk:
install_java_sdk:

install_nodejs_sdk: .make/install_nodejs_sdk
.make/install_nodejs_sdk: .make/build_nodejs
	yarn link --cwd $(WORKING_DIR)/sdk/nodejs/bin
	@touch $@

install_python_sdk:

.PHONY: install_dotnet_sdk install_go_sdk install_java_sdk install_nodejs_sdk install_python_sdk

# ---------------------------------------------------------------------------
# Lint
# ---------------------------------------------------------------------------

lint:
	if git grep -ql 'go:embed' -- provider; then git grep -l 'go:embed' -- provider | xargs perl -i -pe 's/go:embed/ goembed/g'; fi
	cd provider && golangci-lint run --path-prefix provider -c ../.golangci.yml; LINT_EXIT=$$?; \
	if git grep -ql 'goembed'; then git grep -l 'goembed' | xargs perl -i -pe 's/ goembed/go:embed/g'; fi; \
	exit $$LINT_EXIT

lint.fix:
	if git grep -ql 'go:embed' -- provider; then git grep -l 'go:embed' -- provider | xargs perl -i -pe 's/go:embed/ goembed/g'; fi
	cd provider && golangci-lint run --path-prefix provider -c ../.golangci.yml --fix; LINT_EXIT=$$?; \
	if git grep -ql 'goembed'; then git grep -l 'goembed' | xargs perl -i -pe 's/ goembed/go:embed/g'; fi; \
	exit $$LINT_EXIT

.PHONY: lint lint.fix

# ---------------------------------------------------------------------------
# Provider binary
# ---------------------------------------------------------------------------

define build_provider_cmd
cd provider && GOOS=$(1) GOARCH=$(2) CGO_ENABLED=0 go build $(PULUMI_PROVIDER_BUILD_PARALLELISM) \
  -o "$(3)" -ldflags "$(LDFLAGS)" $(PROJECT)/$(PROVIDER_PATH)/cmd/$(PROVIDER)
endef

provider: bin/$(PROVIDER)

provider_no_deps:
	$(call build_provider_cmd,$(shell go env GOOS),$(shell go env GOARCH),$(WORKING_DIR)/bin/$(PROVIDER))

bin/$(PROVIDER): .make/schema
	$(call build_provider_cmd,$(shell go env GOOS),$(shell go env GOARCH),$(WORKING_DIR)/bin/$(PROVIDER))

.PHONY: provider provider_no_deps

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

test: export PATH := $(WORKING_DIR)/bin:$(PATH)
test:
	cd examples && $(GO_TEST_EXEC) -v -tags=$(TESTTAGS) -parallel $(TESTPARALLELISM) -timeout 2h $(value GOTESTARGS)

.PHONY: test

test_provider:
	cd provider && $(GO_TEST_EXEC) -v -short \
		-coverprofile="coverage.txt" \
		-parallel $(TESTPARALLELISM) \
		./...

.PHONY: test_provider

# ---------------------------------------------------------------------------
# Schema / tfgen
# ---------------------------------------------------------------------------

tfgen: schema
schema: .make/schema
tfgen_no_deps: .make/schema

.make/schema: export PULUMI_HOME := $(WORKING_DIR)/.pulumi
.make/schema: export PULUMI_CONVERT := $(PULUMI_CONVERT)
.make/schema: export PULUMI_CONVERT_EXAMPLES_CACHE_DIR := $(WORKING_DIR)/.pulumi/examples-cache
.make/schema: export PULUMI_DISABLE_AUTOMATIC_PLUGIN_ACQUISITION := $(PULUMI_CONVERT)
.make/schema: export PULUMI_MISSING_DOCS_ERROR := $(PULUMI_MISSING_DOCS_ERROR)
.make/schema: bin/$(CODEGEN) .make/mise_install
.make/schema: | mise_env
	$(WORKING_DIR)/bin/$(CODEGEN) schema --out provider/cmd/$(PROVIDER)
	(cd provider && VERSION=$(PROVIDER_VERSION) go generate cmd/$(PROVIDER)/main.go)
	@touch $@

tfgen_build_only: bin/$(CODEGEN)

bin/$(CODEGEN): provider/*.go provider/go.* provider/cmd/$(CODEGEN)/*.go provider/pkg/version/*.go
	(cd provider && go build $(PULUMI_PROVIDER_BUILD_PARALLELISM) \
	  -o $(WORKING_DIR)/bin/$(CODEGEN) \
	  -ldflags "$(LDFLAGS_PROJ_VERSION) $(LDFLAGS_EXTRAS)" \
	  $(PROJECT)/$(PROVIDER_PATH)/cmd/$(CODEGEN))

.PHONY: tfgen schema tfgen_no_deps tfgen_build_only

# ---------------------------------------------------------------------------
# Clean
# ---------------------------------------------------------------------------

clean:
	rm -rf sdk/{dotnet,nodejs,go,python}
	rm -rf bin/*
	rm -rf .make/*
	rm -rf "$(GEN_PULUMI_CONVERT_EXAMPLES_CACHE_DIR)"
	if dotnet nuget list source | grep "$(WORKING_DIR)/nuget"; then \
		dotnet nuget remove source "$(WORKING_DIR)/nuget" \
	; fi

.PHONY: clean

# ---------------------------------------------------------------------------
# Cross-build helper (used by goreleaser)
# ---------------------------------------------------------------------------

provider_dist: .make/schema
	$(call build_provider_cmd,$(GOOS),$(GOARCH),$(WORKING_DIR)/bin/$(PROVIDER))

.PHONY: provider_dist
