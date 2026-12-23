#!/usr/bin/env bash
# One-time setup on your Mac (free): installs XcodeGen if needed, generates the Xcode project, opens it.
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -f Config/Secrets.xcconfig ]; then
  cp Config/Secrets.template.xcconfig Config/Secrets.xcconfig
  read -r -p "Apple Team ID (leave blank and pick your Apple ID in Xcode's Signing tab instead): " TEAM || true
  sed -i '' "s|^PP_TEAM_ID =.*|PP_TEAM_ID = ${TEAM:-}|" Config/Secrets.xcconfig
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then brew install xcodegen
  else
    echo "Installing Homebrew first (free)…"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    eval "$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv)"
    brew install xcodegen
  fi
fi

xcodegen generate
open PitchPulse.xcodeproj
echo "Done. In Xcode: plug in your iPhone, choose it at the top, press ▶ Run."
