.PHONY: help build build-debug market check test clean
export EXT BASE_URL PACKAGES

help:
	@echo "HeraMind Marketplace"
	@echo "  make build EXT=weather-forecast   Build a native .nep (omit EXT to build all)"
	@echo "  make build-debug EXT=<id>         Compile without packaging"
	@echo "  make market BASE_URL=<url> PACKAGES='<packages>'  Stage a local catalog"
	@echo "  make check                       Run marketplace, frontend and pilot crate tests"
	@echo "  make clean                       Remove local build artifacts"

build:
	@if [ -n "$$EXT" ]; then ./build.sh --single "$$EXT"; else ./build.sh; fi

build-debug:
	@if [ -n "$$EXT" ]; then ./build.sh --debug --single "$$EXT"; else ./build.sh --debug; fi

market:
	@./release.sh --base-url "$$BASE_URL" $$PACKAGES

check test:
	bash -n build.sh && bash -n release.sh
	python3 -m unittest discover -s scripts -p 'test_heramind_market.py'
	node --experimental-strip-types --test packages/extension-client/index.test.ts
	cargo test -p heramind-ext -p weather-forecast -p paddle-ocr-vl

clean:
	cargo clean
	rm -rf dist/heramind extensions/*/frontend/dist
