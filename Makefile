# Copyright 2026 IBM Corporation
# Author: simon.ai@ibm.com
SHELL=/bin/bash -u

export GOPATH ?= $(shell echo $(CURDIR) | sed -e 's,/src/.*,,')
BASE    := ${PWD}
PACKAGE  := ibm-fusion-hub

ABSOLUTE_PROJECT  = $(GOPATH)/src/ibm-fusion-hub
PROJECT        := $(shell realpath --relative-to=$(CURDIR) $(ABSOLUTE_PROJECT) 2>/dev/null || echo .)
FIND_PROJECT_DIRS  = find $(PROJECT) -mindepth 1 -maxdepth 1 -type d -not -name vendor -not -name '_vendor-*'
PROJECT_DIRS      := $(shell $(FIND_PROJECT_DIRS) 2>/dev/null || echo .)
FIND_PROJECT_FILES = find $(PROJECT_DIRS) -name '*.go' 2>/dev/null
PROJECT_FILES     := $(shell $(FIND_PROJECT_FILES) || echo .)

BIN     := $(shell realpath --relative-to=$(CURDIR) $(GOPATH)/bin/ 2>/dev/null || echo bin)

VERSION ?= v1.0.0
REGISTRY ?= quay.io/ibm
IMAGE_NAME ?= fusion-hub

.PHONY: all
all: build

.PHONY: build
build:
	@echo Building IBM Fusion Hub in bin/${PACKAGE}...
	@mkdir -p bin
	@go build -o bin/${PACKAGE} main.go

.PHONY: build-static
build-static:
	@echo Building static binary in bin/${PACKAGE}_static...
	@mkdir -p bin
	@CGO_ENABLED=0 GOOS=linux go build -a -ldflags '-extldflags "-static"' -o bin/${PACKAGE}_static main.go

.PHONY: build-image
build-image:
	@echo Building container image...
	@docker build -t $(REGISTRY)/$(IMAGE_NAME):$(VERSION) .
	@docker tag $(REGISTRY)/$(IMAGE_NAME):$(VERSION) $(REGISTRY)/$(IMAGE_NAME):latest

.PHONY: push-image
push-image:
	@echo Pushing container image...
	@docker push $(REGISTRY)/$(IMAGE_NAME):$(VERSION)
	@docker push $(REGISTRY)/$(IMAGE_NAME):latest

.PHONY: clean
clean:
	@echo Cleaning build artifacts...
	@rm -rf bin
	@rm -rf vendor

.PHONY: test
test:
	@echo Running unit tests...
	@go test -v -run Unit ./...

.PHONY: integration
integration:
	@echo Running integration tests...
	@go test -v -run Integration ./...

.PHONY: fmt
fmt:
	@echo Formatting code...
	@go fmt ./...

.PHONY: vet
vet:
	@echo Running go vet...
	@go vet ./...

.PHONY: lint
lint:
	@echo Running golangci-lint...
	@golangci-lint run ./...

.PHONY: mod-tidy
mod-tidy:
	@echo Tidying go modules...
	@go mod tidy

.PHONY: mod-vendor
mod-vendor:
	@echo Vendoring dependencies...
	@go mod vendor

.PHONY: help
help:
	@echo "IBM Fusion Hub - Makefile targets:"
	@echo "  build         - Build the binary"
	@echo "  build-static  - Build static binary for containers"
	@echo "  build-image   - Build container image"
	@echo "  push-image    - Push container image to registry"
	@echo "  clean         - Remove build artifacts"
	@echo "  test          - Run unit tests"
	@echo "  integration   - Run integration tests"
	@echo "  fmt           - Format code"
	@echo "  vet           - Run go vet"
	@echo "  lint          - Run golangci-lint"
	@echo "  mod-tidy      - Tidy go modules"
	@echo "  mod-vendor    - Vendor dependencies"