#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")/.."

./scripts/package-release.sh

APP_DESTINATION="/Applications/ParaVoice.app"
rm -rf "$APP_DESTINATION"
cp -R dist/ParaVoice.app "$APP_DESTINATION"

echo "Installed $APP_DESTINATION"
echo "Open it with: open /Applications/ParaVoice.app"
