.PHONY: build test test-docker

ROOT := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))

build:
	docker build -t boilerplate "$(ROOT)"

test:
	cd "$(ROOT)testing/tests" && go test ./...

test-docker:
	# DinD on k8s runners often can't see /runner-work bind mounts; stream sources in.
	tar -C "$(ROOT)testing/tests" -cf - . | docker run --rm -i -w /src golang:1.26-alpine sh -c 'tar -xf - && go test ./...'
