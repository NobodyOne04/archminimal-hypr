# archminimal-hypr — run `make help`.
#
#   make deps      install packages (all from the official repos)
#   make install   link configs into ~/.config (existing files are backed up)
#   make reload    apply changes to the running session
#   make uninstall remove the links and restore your previous files

SHELL := /bin/bash
.DEFAULT_GOAL := help

QS          := qs -c archminimal
OPEN        := $(shell command -v xdg-open 2>/dev/null || command -v open 2>/dev/null)

PACKAGES := hyprland hypridle hyprlock hyprpolkitagent xdg-desktop-portal-hyprland \
            kitty firefox quickshell qt6-svg \
            papirus-icon-theme ttf-jetbrains-mono ttf-jetbrains-mono-nerd \
            pipewire pipewire-pulse wireplumber playerctl brightnessctl \
            upower power-profiles-daemon bluez bluez-utils bluetui iw impala \
            grim slurp wl-clipboard btop fastfetch yazi pulsemixer \
            cliphist satty hyprsunset libnotify

.PHONY: help deps services privacy check preview install uninstall cursor status reload restart-shell lint logs memory

SUDO_TARGETS := deps services privacy
# Root runs code only from a root-owned checkout (archminimal-setup ADR-0013). As root every
# target (lint and help run this checkout's code too), and as the user the ones that call sudo,
# however make reaches them, stop before anything runs unless this checkout and each folder above
# it are root's alone, and every makefile read comes from it. Fails closed: only an exact "ok"
# passes (a make error, so `make -i` can't skip it), only a valid non-root `id` skips the check as
# root, a failed `find` counts as a match. The path comes from
# `pwd -P`, never from make's text, and keeps a trailing newline ("x" guards it). No symlinks:
# none are committed, and one could lead root to a file a user owns.
CHECKOUT_SH = d=$$(pwd -P && echo x) && d=$${d%?x} && [ -n "$$d" ] && [ -z "$${d%%/*}" ] || { echo "(no-path)"; exit 0; }; \
	bad=$$({ find "$$d" \( -type l -o ! -user root -o -perm /022 \) -print -quit || echo "(find-failed)"; \
	while [ "$$d" != / ]; do d=$$(dirname -- "$$d" && echo x) && d=$${d%?x} && [ -n "$$d" ] && [ -z "$${d%%/*}" ] || { echo "(no-parent)"; break; }; \
	find "$$d" -maxdepth 0 \( ! -user root -o -perm /022 \) -print || echo "(find-failed)"; done; } 2>&1); \
	if [ -z "$$bad" ]; then echo ok; else echo "$$bad"; fi
CHECKOUT_MSG = is not root-owned, is writable by others or is a link, or a makefile from outside it was read: root runs code only from a root-owned checkout (archminimal-setup ADR-0013). Use the one in /opt/archminimal, or make -C /opt/archminimal/archminimal-setup try REPO=<repo> BRANCH=<branch> for a branch
# a makefile from outside this tree (make -f, MAKEFILES) is one more "bad" word; make splits a
# path with a space into words, so a word that doesn't resolve counts as outside too
CHECKOUT_MK = $(if $(or $(filter-out $(realpath $(CURDIR))/%,$(realpath $(MAKEFILE_LIST)) $(abspath $(MAKEFILE_LIST))),$(filter-out $(words $(MAKEFILE_LIST)),$(words $(realpath $(MAKEFILE_LIST))))),(outside-makefile))
# ok only if the check printed exactly "ok"
checkout_ok = $(and $(filter ok,$(1)),$(if $(filter-out ok,$(1)),,y))
ifneq ($(shell u=$$(id -u 2>/dev/null) && [ "$$u" -gt 0 ] 2>/dev/null && echo user),user)
CHECKOUT := $(shell $(CHECKOUT_SH)) $(CHECKOUT_MK)
ifeq ($(call checkout_ok,$(CHECKOUT)),)
$(error $(or $(firstword $(CHECKOUT)),this checkout) $(CHECKOUT_MSG))
endif
endif
ifneq ($(strip $(SUDO_TARGETS)),)
.PHONY: checkout-guard
$(SUDO_TARGETS): checkout-guard
checkout-guard:
	$(eval CHECKOUT := $(shell $(CHECKOUT_SH)) $(CHECKOUT_MK))$(if $(call checkout_ok,$(CHECKOUT)),@:,$(error $(or $(firstword $(CHECKOUT)),this checkout) $(CHECKOUT_MSG)))
endif


help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*##/ {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

deps: ## Install all packages (asks for sudo; everything is in the official repos)
	sudo pacman -S --needed $(PACKAGES)
	@$(MAKE) --no-print-directory services

services: ## Enable bluetooth and power profiles (asks for sudo)
	sudo systemctl enable --now bluetooth.service power-profiles-daemon.service

privacy: ## Install the camera kill switch: root helper + polkit action and rule (asks for sudo; ADR-0012)
	@# copied, not linked: a user-writable checkout must not change what root runs
	sudo install -D -o root -g root -m 755 bin/archminimal-camera /usr/local/bin/archminimal-camera
	sudo install -D -o root -g root -m 644 privacy/org.archminimal.camera.policy /usr/share/polkit-1/actions/org.archminimal.camera.policy
	sudo install -D -o root -g root -m 644 privacy/50-archminimal-camera.rules /etc/polkit-1/rules.d/50-archminimal-camera.rules
	@echo "Done. 'make restart-shell' to pick it up."

check: ## Verify that the tools, fonts and icon theme are present
	@ok=1; \
	for c in Hyprland hyprctl hypridle hyprlock hyprsunset qs kitty grim slurp satty wl-copy wl-paste cliphist wpctl brightnessctl playerctl btop; do \
		if command -v $$c >/dev/null 2>&1; then printf "  ok       %s\n" $$c; else printf "  MISSING  %s\n" $$c; ok=0; fi; \
	done; \
	for f in "JetBrains Mono" "JetBrainsMono Nerd Font"; do \
		if fc-list 2>/dev/null | grep -q "$$f"; then echo "  ok       font: $$f"; else echo "  MISSING  font: $$f"; ok=0; fi; \
	done; \
	if [ -d /usr/share/icons/Papirus-Dark ]; then echo "  ok       icons: Papirus-Dark"; else echo "  MISSING  icons: Papirus-Dark"; ok=0; fi; \
	if [ -x /usr/local/bin/archminimal-camera ]; then echo "  ok       camera switch (make privacy)"; \
	else echo "  off      camera switch: not installed (optional: make privacy)"; fi; \
	for s in bluetooth power-profiles-daemon; do \
		printf "  %-8s %s\n" "$$(systemctl is-active $$s 2>/dev/null || echo off)" "service: $$s"; \
	done; \
	[ $$ok -eq 1 ] || { echo "run 'make deps' to install what is missing"; exit 1; }

preview: ## Open the HTML design preview in a browser
	$(OPEN) preview/index.html

install: ## Link configs into ~/.config (backs up anything already there)
	@bin/links.sh install
	@$(MAKE) --no-print-directory cursor
	@mkdir -p $${XDG_STATE_HOME:-$$HOME/.local/state}/archminimal
	@echo
	@echo "Done. In Hyprland run 'make reload', or log in to a Hyprland session."

uninstall: ## Remove the links and restore the backed-up files
	@bin/links.sh uninstall
	rm -rf $(CURSOR_DIR)

CURSOR_DIR := $${XDG_DATA_HOME:-$$HOME/.local/share}/icons/archminimal

cursor: ## Build the Arch-logo cursor (cursor/archminimal) into ~/.local/share/icons and apply it
	@tmp=$$(mktemp -d) && hyprcursor-util --create cursor/archminimal -o $$tmp >/dev/null \
		&& rm -rf $(CURSOR_DIR) && mkdir -p $$(dirname $(CURSOR_DIR)) && mv $$tmp/theme_archminimal $(CURSOR_DIR); rm -rf $$tmp
	@hyprctl setcursor archminimal 24 >/dev/null 2>&1 || true

status: ## Show which configs are linked and whether the shell is running
	@bin/links.sh status
	@if pgrep -f "^$(QS)$$" >/dev/null; then echo "  running  quickshell (archminimal)"; else echo "  stopped  quickshell (archminimal)"; fi

reload: ## Reload Hyprland and restart the bar/launcher
	hyprctl reload
	@$(MAKE) --no-print-directory restart-shell

restart-shell: ## Restart only the quickshell bar/launcher
	@state=$$($(QS) ipc call lock isLocked 2>/dev/null); \
	if [ "$$state" = true ]; then \
		echo "the screen is locked by this shell; unlock first (restarting it would drop the lock screen)"; exit 1; fi; \
	if [ "$$state" != false ] && pgrep -f "^$(QS)$$" >/dev/null; then \
		echo "the shell runs but doesn't answer: its lock state is unknown, so it stays (make logs)"; exit 1; fi
	@# its supervisor (ADR-0013) starts it again; without one (an older session), start one
	@if pgrep -f "archminimal-supervise $(QS)$$" >/dev/null; then pkill -f "^$(QS)$$"; echo "  restarting (supervised)"; \
	else pkill -f "^$(QS)$$"; sleep 0.3; hyprctl dispatch 'hl.dsp.exec_cmd("'"$$HOME"'/.local/bin/archminimal-supervise $(QS)")'; fi

lint: ## Static checks: shell scripts, JSON, Hyprland config, QML (when tools exist)
	@bash -n bin/links.sh && sh -n quickshell/scripts/stats.sh && sh -n bin/archminimal-camera && sh -n bin/archminimal-lock && sh -n bin/archminimal-supervise && echo "  ok   shell syntax"
	@if command -v shellcheck >/dev/null; then shellcheck bin/links.sh quickshell/scripts/stats.sh bin/archminimal-camera bin/archminimal-lock bin/archminimal-supervise test/lock-scripts.sh && echo "  ok   shellcheck"; \
	else echo "  skip shellcheck (not installed)"; fi
	@sh test/lock-scripts.sh
	@python3 -c 'import json,re; json.loads(re.sub(r"(?m)^\s*//.*$$", "", open("fastfetch/config.jsonc").read()))' && echo "  ok   fastfetch json"
	@if command -v Hyprland >/dev/null; then Hyprland --verify-config --config hypr/hyprland.lua && echo "  ok   hyprland.lua"; \
	else echo "  skip hyprland --verify-config (not installed)"; fi
	@# Arch keeps qmllint in /usr/lib/qt6/bin, which isn't on PATH
	@q=$$(command -v qmllint6 || command -v qmllint || ls /usr/lib/qt6/bin/qmllint 2>/dev/null); \
	if [ -n "$$q" ]; then $$q quickshell/*.qml || true; echo "  ran  qmllint (warnings above, if any)"; \
	else echo "  skip qmllint (not installed)"; fi

logs: ## Show the bar/launcher log
	$(QS) log

memory: ## Show memory used by the desktop pieces
	@ps -C quickshell,qs,Hyprland,hypridle,kitty -o rss=,comm= 2>/dev/null | \
		awk '{ printf "  %-12s %6.1f MB\n", $$2, $$1/1024; t += $$1 } END { printf "  %-12s %6.1f MB\n", "total", t/1024 }'
