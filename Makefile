DUNE ?= opam exec -- dune
DREAM_PORT ?= 8080

.PHONY: all build test fmt run opam clean

all: build

build: ## ビルド
	$(DUNE) build

test: ## 全レイヤーのテスト (domain / usecase / gateway / rest / e2e)
	$(DUNE) runtest

fmt: ## ocamlformat で整形
	$(DUNE) fmt

run: ## API を起動 (make run DREAM_PORT=9090)
	DREAM_PORT=$(DREAM_PORT) $(DUNE) exec user_api

opam: ## dune-project から user_api.opam を生成し直す
	-$(DUNE) build @install
	$(DUNE) promote user_api.opam

clean:
	$(DUNE) clean
