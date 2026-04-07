#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")/.."
./scripts/build-app.sh
open build/ParaVoice.app
