.DEFAULT_GOAL := help

PHP ?= php
COMPOSER ?= composer
PHPSTAN_DIR ?= tools/phpstan
PHPSTAN_BIN := $(PHPSTAN_DIR)/vendor/bin/phpstan
PHPSTAN_MEMORY_LIMIT ?= 1G

PHPSTAN_VERSION ?= 2.4.0
EXTENSION_INSTALLER_VERSION ?= 1.4.4
PHPSTAN_SECURITY_VERSION ?= 0.3.0
PHPSTAN_DISALLOWED_CALLS_VERSION ?= 4.15.1

.PHONY: help phpstan-install phpstan phpstan-baseline phpstan-clean up down build logs shell

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*##"; printf "Usage: make <target>\n\nTargets:\n"} /^[a-zA-Z0-9_-]+:.*?##/ { printf "  %-18s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

$(PHPSTAN_BIN):
	@$(MAKE) phpstan-install

phpstan-install: ## Install PHPStan and security/taint extensions into tools/phpstan
	@mkdir -p $(PHPSTAN_DIR)
	@test -f $(PHPSTAN_DIR)/composer.json || $(COMPOSER) --working-dir=$(PHPSTAN_DIR) init --name="bludit/static-analysis-tools" --no-interaction
	$(COMPOSER) --working-dir=$(PHPSTAN_DIR) config allow-plugins.phpstan/extension-installer true
	$(COMPOSER) --working-dir=$(PHPSTAN_DIR) require \
		"phpstan/phpstan:$(PHPSTAN_VERSION)" \
		"phpstan/extension-installer:$(EXTENSION_INSTALLER_VERSION)" \
		"nth-root/phpstan-security:$(PHPSTAN_SECURITY_VERSION)" \
		"spaze/phpstan-disallowed-calls:$(PHPSTAN_DISALLOWED_CALLS_VERSION)" \
		--no-interaction

phpstan: $(PHPSTAN_BIN) ## Run PHPStan security & taint static analysis
	$(PHP) $(PHPSTAN_BIN) analyse --memory-limit=$(PHPSTAN_MEMORY_LIMIT) --no-progress

phpstan-baseline: $(PHPSTAN_BIN) ## Regenerate and normalize phpstan-baseline.neon
	$(PHP) $(PHPSTAN_BIN) analyse --generate-baseline=phpstan-baseline.neon --memory-limit=$(PHPSTAN_MEMORY_LIMIT) --no-progress
	@$(PHP) -r '$$c=file_get_contents("phpstan-baseline.neon");preg_match_all("/\t\t-\n\t\t\tmessage: \x27([^\x27]+)\x27\n\t\t\tidentifier: ([^\n]+)\n\t\t\tcount: (\d+)\n\t\t\tpath: ([^\n]+)\n/",$$c,$$ms,PREG_SET_ORDER);$$r=[];foreach($$ms as $$m){$$msg=preg_replace("/tainted value from .+? is passed to /","tainted value from .+ is passed to ",$$m[1]);$$k=$$m[4]."\0".$$m[2]."\0".$$msg;if(!isset($$r[$$k])){$$r[$$k]=["m"=>$$msg,"i"=>$$m[2],"c"=>0,"p"=>$$m[4]];}$$r[$$k]["c"]+=(int)$$m[3];}$$o="parameters:\n\tignoreErrors:\n";foreach($$r as $$e){$$o.="\t\t-\n\t\t\tmessage: \x27".$$e["m"]."\x27\n\t\t\tidentifier: ".$$e["i"]."\n\t\t\tcount: ".$$e["c"]."\n\t\t\tpath: ".$$e["p"]."\n\n";}file_put_contents("phpstan-baseline.neon",rtrim($$o)."\n");echo "Normalized baseline: ".count($$r)." entries, ".array_sum(array_column($$r,"c"))." total findings.\n";'

phpstan-clean: ## Remove PHPStan cache directory
	rm -rf $(PHPSTAN_DIR)/.cache

up: ## Start Bludit with Docker Compose
	docker compose up -d

down: ## Stop Bludit Docker Compose stack
	docker compose down

build: ## Build the Bludit Docker image
	docker compose build

logs: ## Tail Bludit Docker Compose logs
	docker compose logs -f

shell: ## Open a shell in the running Bludit container
	docker compose exec bludit bash
