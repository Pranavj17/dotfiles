#!/usr/bin/env bash
# Post-switch verification for Phase 1.
# Each block can fail independently; we collect failures and exit non-zero at the end.
set -u
fail=0
ok()  { printf '  ok  %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; fail=1; }

if [ -z "${SKIP_FLAKE_CHECK:-}" ]; then
  echo "== flake check =="
  ( cd "$(dirname "$0")/.." && nix flake check --no-build 2>/dev/null ) && ok "nix flake check" || bad "nix flake check"
fi

# More blocks appended in later tasks (shelltest, starship prompt, har-extract, etc.)

echo "== ~/.local/bin scripts =="
for s in har-extract elixir-version-cached; do
  [ -L "$HOME/.local/bin/$s" ] && [ -x "$HOME/.local/bin/$s" ] && ok "$s symlink+exec" || bad "$s symlink+exec"
done

echo "== shelltest (secret helper) =="
bash "$HOME/.config/shell-tests/run.sh" >/dev/null && ok "shelltest" || bad "shelltest"

echo "== starship prompt renders =="
( cd "$HOME" && starship prompt --terminal-width=120 >/dev/null ) && ok "starship prompt" || bad "starship prompt"

echo "== Claude cleanup =="
# settings.json is now Claude Code's own file; only a leftover dotfiles symlink is stale.
if [ -L "$HOME/.claude/settings.json" ]; then
  bad "stale symlink: $HOME/.claude/settings.json"
else
  ok "not a dotfiles symlink: $HOME/.claude/settings.json"
fi
plist="$HOME/Library/LaunchAgents/com.claude-bot.daemon.plist"
if [ -e "$plist" ] || [ -L "$plist" ]; then
  bad "stale artifact: $plist"
else
  ok "absent: $plist"
fi

echo
[ "$fail" -eq 0 ] && echo "✅ smoke PASSED" || echo "❌ smoke FAILED"
exit "$fail"
