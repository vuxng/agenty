#!/bin/sh
# Xcode Cloud runs this after clone and before it looks for a shared scheme.
# Agenty.xcodeproj is generated from project.yml and is not committed.
set -eu

echo "==> ci_post_clone.sh starting"

REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-}"
if [ -z "$REPO_ROOT" ]; then
  SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
  REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
fi
cd "$REPO_ROOT"
echo "==> repo root: $REPO_ROOT"

export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_INSTALL_CLEANUP=1
export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
export GIT_HTTP_MAX_REQUESTS=1

if command -v xcodegen >/dev/null 2>&1; then
  echo "==> xcodegen already installed: $(command -v xcodegen)"
else
  echo "==> installing xcodegen with Homebrew"
  if ! brew install xcodegen; then
    echo "==> first brew install failed; retrying once"
    sleep 3
    brew install xcodegen
  fi
fi

echo "==> xcodegen generate"
xcodegen generate

if [ ! -d Agenty.xcodeproj ]; then
  echo "error: Agenty.xcodeproj missing after xcodegen generate" >&2
  ls -la
  exit 1
fi

SCHEME="Agenty.xcodeproj/xcshareddata/xcschemes/AgentyiOS.xcscheme"
if [ ! -f "$SCHEME" ]; then
  echo "error: shared AgentyiOS scheme missing at $SCHEME" >&2
  ls -la Agenty.xcodeproj/xcshareddata/xcschemes || true
  exit 1
fi

echo "==> Agenty.xcodeproj and shared AgentyiOS scheme ready"
