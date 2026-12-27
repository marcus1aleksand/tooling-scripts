#!/usr/bin/env bash
# Regression tests for the version detection and the outdated reporting in
# tooling_setup.sh.
#
# Run with: bash tests/test_version_detection.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=../tooling_setup.sh
source "$REPO_ROOT/tooling_setup.sh"

FAILURES=0

pass() { printf '  ok   - %s\n' "$1"; }

fail_case() {
  printf '  FAIL - %s\n' "$1"
  FAILURES=$((FAILURES + 1))
}

assert_eq() {
  local expected="$1" actual="$2" message="$3"
  if [[ "$expected" == "$actual" ]]; then
    pass "$message"
  else
    fail_case "$message (expected '$expected', got '$actual')"
  fi
}

# A brew mock that answers the queries the script makes.
MOCK_DIR="$(mktemp -d)"
trap 'rm -rf "$MOCK_DIR"' EXIT

cat >"$MOCK_DIR/brew" <<'MOCK'
#!/bin/bash
case "$*" in
  "list --versions git") echo "git 2.98.0" ;;
  "list --versions kubectl") echo "kubectl 1.31.0" ;;
  "list --versions --cask iterm2") echo "iterm2 3.7.11" ;;
  "outdated --formula") printf 'git\njq\n' ;;
  "outdated --cask") printf 'iterm2\n' ;;
esac
exit 0
MOCK
chmod +x "$MOCK_DIR/brew"
PATH="$MOCK_DIR:$PATH"
export PATH

echo "tooling-scripts version detection"

# --- The installed version is read from brew list --versions -----------------
# "brew info" ends with a token that is not the version, so the fallback used
# to report "HEAD" for a formula and "(auto_updates)" for a cask.
assert_eq "2.98.0" "$(brew_installed_version git formula)" \
  "the formula version is read from brew list --versions"
assert_eq "3.7.11" "$(brew_installed_version iterm2 cask)" \
  "the cask version is read from brew list --versions"
assert_eq "" "$(brew_installed_version not-installed formula)" \
  "a package that is not installed has no version"

# --- The outdated list decides whether an update is needed ------------------
# The exit code of "brew outdated --formula <name>" is 1 for outdated tools as
# well, so the list itself has to be inspected.
refresh_outdated_lists

if tool_is_outdated git formula; then
  pass "an outdated formula is detected"
else
  fail_case "an outdated formula is detected"
fi

if tool_is_outdated iterm2 cask; then
  pass "an outdated cask is detected"
else
  fail_case "an outdated cask is detected"
fi

if tool_is_outdated kubectl formula; then
  fail_case "a formula that is not outdated is not detected"
else
  pass "a formula that is not outdated is not detected"
fi

if tool_is_outdated google-chrome cask; then
  fail_case "a cask that is not outdated is not detected"
else
  pass "a cask that is not outdated is not detected"
fi

if [[ $FAILURES -gt 0 ]]; then
  printf '\n%d check(s) failed\n' "$FAILURES"
  exit 1
fi

printf '\nAll checks passed\n'
