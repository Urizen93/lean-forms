# Run from the lean-forms repository root.
.DEFAULT_GOAL := run
common_dir := $(shell git rev-parse --path-format=absolute --git-common-dir)
WEB3_APP_DIR ?= $(common_dir)/../../docuclerk-app-blp
dist := dev/web3/dist
compose := docker compose -f docker-compose.yaml -f "$(CURDIR)/dev/web3/compose.yaml"

.PHONY: run build check

run: check build
	@echo 'Sign in at http://localhost:5173 and open'
	@echo '/__lean_forms__/index.html?organization=<organization-id>'
	cd "$(WEB3_APP_DIR)" && LEAN_FORMS_DIST="$(CURDIR)/$(dist)" $(compose) up local-development \
		--attach-dependencies --build --force-recreate --remove-orphans -V

check:
	@test -f "$(WEB3_APP_DIR)/src/dev/lean-forms-auth.ts" || \
		{ echo "Missing app auth module. Check WEB3_APP_DIR and the app branch."; exit 1; }
	@test -f "$(WEB3_APP_DIR)/.env" || { echo "Missing app .env. See dev/web3/README.md."; exit 1; }

build:
	lake build Forms.Runtime.Web
	$(MAKE) -f wasm/makefile
	mkdir -p $(dist)
	node_modules/.bin/esbuild dev/web3/host.tsx --bundle --format=esm --jsx=automatic \
		--outfile=$(dist)/host.js
	lake env lean --run dev/web3/FormStart.lean > $(dist)/start.json.tmp
	mv $(dist)/start.json.tmp $(dist)/start.json
	cp web/dist/wasm/forms.mjs web/dist/wasm/forms.wasm web/style.css dev/web3/index.html $(dist)/
