.DEFAULT_GOAL := help

BIN      := jz
VERSION  ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)
LDFLAGS  := -s -w -X github.com/nao1215/jsonize/internal/buildinfo.Version=$(VERSION)
GOLANGCI := v2.15.0
PKGS     := ./...

.PHONY: build
build: ## Build the jz binary into ./dist
	CGO_ENABLED=0 go build -trimpath -ldflags '$(LDFLAGS)' -o dist/$(BIN) ./cmd/jz

.PHONY: install
install: ## Install jz into $(go env GOPATH)/bin
	CGO_ENABLED=0 go install -trimpath -ldflags '$(LDFLAGS)' ./cmd/jz

.PHONY: clean
clean: ## Remove build and test artifacts
	rm -rf dist cover.out cover.html

.PHONY: fmt
fmt: ## Format Go code with gofmt
	gofmt -s -w .

.PHONY: vet
vet: ## Run go vet
	go vet $(PKGS)

.PHONY: lint
lint: ## Run golangci-lint for every operating system jz is built for
	@for os in linux darwin windows freebsd openbsd netbsd; do echo "== GOOS=$$os"; GOOS=$$os golangci-lint run ./... || exit 1; done

.PHONY: test
test: ## Run unit and golden tests with coverage
	go test -cover -coverpkg=$(PKGS) -coverprofile=cover.out $(PKGS)

.PHONY: test-race
test-race: ## Run unit tests with the race detector
	go test -race -timeout 10m $(PKGS)

.PHONY: coverage
coverage: test ## Produce cover.html from the coverage profile
	go tool cover -html=cover.out -o cover.html
	go tool cover -func=cover.out | tail -1

.PHONY: registry-test
registry-test: ## Validate the official definitions, run their golden cases and check they read nothing else
	go test ./registry -count=1

.PHONY: registry-update-golden
registry-update-golden: ## Rewrite the expected JSON of every fixture, then review `git diff`
	go test ./registry -update -count=1
	@echo "golden files rewritten; review them with: git diff"

.PHONY: registry-update-schema
registry-update-schema: ## Rewrite registry/schemas from the definitions (BREAKING=cmd/variant,... to publish a breaking change)
	go test ./registry -run '^TestSchemas$$' -count=1 -update-schema -break '$(BREAKING)'
	@echo "schemas rewritten; review them with: git diff registry/schemas"

.PHONY: schema-check
schema-check: ## Validate every fixture against its published schema with an independent validator (needs python3 -m pip install jsonschema)
	python3 scripts/check_schemas.py

.PHONY: fuzz
fuzz: ## Run every fuzz target briefly (FUZZTIME=10s)
	@for t in $$(grep -rhoE 'func (Fuzz[A-Za-z0-9_]+)' --include='*_test.go' cmd internal pkg registry | awk '{print $$2}' | sort -u); do \
		pkg=./$$(grep -rlE "func $$t\(" --include='*_test.go' cmd internal pkg registry | head -1 | xargs dirname); \
		echo "== $$t ($$pkg)"; go test -run '^$$' -fuzz "^$$t$$" -fuzztime $${FUZZTIME:-10s} $$pkg || exit 1; \
	done

.PHONY: bench
bench: ## Measure jz with the himorime suite in bench/ (requires himorime on PATH)
	himorime run bench

.PHONY: bench-compare
bench-compare: ## Compare main with the working tree on the himorime suite (BASE=main)
	himorime compare --against $${BASE:-main} bench

.PHONY: bench-docs
bench-docs: ## Measure jz against jc and jo and rewrite the Benchmarks section of website/content/compare.md (needs himorime, jc, jo, jq, taskset)
	himorime run --format markdown --output website/content/compare.md --section benchmarks bench/compare
	sed "s/measured on [0-9-]* at commit [0-9a-f]*/measured on $$(date -u +%F) at commit $$(git rev-parse --short=8 HEAD)/" website/content/compare.md > website/content/compare.md.tmp
	mv website/content/compare.md.tmp website/content/compare.md

.PHONY: e2e
e2e: build ## Run the atago end-to-end suite (requires atago on PATH)
	bash ./scripts/run_e2e.sh

.PHONY: website
website: ## Build the documentation site into website/public
	cd website && hugo --gc --minify --cleanDestinationDir

.PHONY: website-serve
website-serve: ## Serve the documentation site locally
	cd website && hugo server --buildDrafts

.PHONY: demo
# vhs v0.12.0 ends ffmpeg before the GIF is written (the frames are made and
# no GIF appears); v0.11.0 records them: go install github.com/charmbracelet/vhs@v0.11.0
demo: build ## Re-record the demo GIFs from demo/*.tape with vhs
	@for t in demo/*.tape; do echo "== $$t"; vhs $$t || exit 1; done

.PHONY: check
check: fmt vet lint test test-race ## Run everything CI runs locally except E2E

.PHONY: tools
tools: ## Install developer tools (golangci-lint, atago, goreleaser, go-licenses)
	go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@$(GOLANGCI)
	go install github.com/nao1215/atago@v0.31.0
	go install github.com/goreleaser/goreleaser/v2@latest
	go install github.com/google/go-licenses/v2@v2.0.1

.PHONY: help
help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'
