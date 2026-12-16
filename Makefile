.PHONY: install switch test update help darwin-activate
DARWIN_CONFIGURATION ?= darwin
HOME_CONFIGURATION ?= home
# Use the installed home-manager; `nix run` looks it up on GitHub again.
HOME_MANAGER ?= $(shell command -v home-manager || echo nix run home-manager/release-24.11 --)

help:
	@echo "make install   - first-time bootstrap on a new machine"
	@echo "make switch    - apply current flake to system + user env (+ run tests)"
	@echo "make test      - run smoke tests (without switching)"
	@echo "make update    - bump flake inputs and switch"
	@echo "Overrides: DARWIN_CONFIGURATION=<name> HOME_CONFIGURATION=<name>"

install:
	@command -v nix >/dev/null || (echo "Install Nix first: sh <(curl -L https://nixos.org/nix/install) --daemon" && exit 1)
	git config core.hooksPath .githooks
	chmod +x .githooks/pre-commit
	$(MAKE) darwin-activate
	nix run home-manager/release-24.11 -- switch --flake .#$(HOME_CONFIGURATION)
	$(MAKE) test

# `switch` applies BOTH layers:
#   1. nix-darwin (system defaults, brew bundle, launchd) — needs sudo.
#   2. home-manager (user env: zsh init, starship, packages, dotfiles).
# darwin-rebuild does NOT activate HM unless wired explicitly; we keep them
# separate so each can be debugged independently.
#
# Build as the invoking user, then sudo only the activation script. `sudo nix`
# evaluates the flake as root, and root's git does not see uncommitted changes
# in this repo, so that path rebuilds the last commit. That commit's Brewfile
# still installs the disabled alacritty cask and `brew bundle` aborts.
#
# Skips what would only repeat work: activating an unchanged system (override
# with FORCE=1) and the flake check, which `make test` still runs.
switch:
	$(MAKE) darwin-activate
	$(HOME_MANAGER) switch --flake .#$(HOME_CONFIGURATION)
	SKIP_FLAKE_CHECK=1 $(MAKE) test

darwin-activate:
	result=$$(mktemp -d)/darwin-system; \
	nix build ".#darwinConfigurations.$(DARWIN_CONFIGURATION).system" --out-link "$$result" --no-eval-cache && \
	bf=$$(grep -o "/nix/store/[a-z0-9]*-Brewfile" "$$result/activate" | head -1) && \
	echo "Brewfile $$bf" && \
	grep -E '^cask ' "$$bf" && \
	if grep -q 'cask "alacritty"' "$$bf"; then \
	  echo "refusing to activate: Brewfile still installs the disabled alacritty cask" >&2; \
	  exit 2; \
	fi && \
	if [ -z "$(FORCE)" ] && [ "$$(readlink -f "$$result")" = "$$(readlink -f /run/current-system)" ]; then \
	  echo "system unchanged, skipping activation (FORCE=1 to run it)"; \
	else \
	  sudo "$$result/activate"; \
	fi

test:
	bash tests/smoke.sh

update:
	nix flake update
	$(MAKE) switch
