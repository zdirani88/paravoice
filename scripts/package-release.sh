#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")/.."

rm -rf dist
mkdir -p dist

./scripts/build-app.sh release dist/ParaVoice.app

ditto -c -k --keepParent dist/ParaVoice.app dist/ParaVoice.zip

echo "Packaged $(pwd)/dist/ParaVoice.app"
echo "Created $(pwd)/dist/ParaVoice.zip"
