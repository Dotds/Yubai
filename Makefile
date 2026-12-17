SHELL := /bin/bash
CC ?= cc
APP := build/余白.app
HEADERS := Sources/Memory.h Sources/View.h
TEST_FLAGS := -std=c11 -ISources -Wall -Wextra -Wno-unused-parameter -Werror
.PHONY: all test sanitize app run universal check package clean

all: app

build:
	mkdir -p build

build/tests: Tests/Tests.c $(HEADERS) | build
	$(CC) $(TEST_FLAGS) -O2 $< -lm -o $@

test: build/tests
	./build/tests

sanitize: | build
	$(CC) $(TEST_FLAGS) -O1 -g -fno-omit-frame-pointer -fsanitize=address,undefined Tests/Tests.c -lm -o build/tests-sanitized
	./build/tests-sanitized

app: test
	./scripts/build.sh native

run: app
	open "$(APP)"

universal: test
	./scripts/build.sh universal

check: universal
	./scripts/verify.sh "$(APP)"

package: check
	./scripts/package.sh

clean:
	rm -rf -- build dist
