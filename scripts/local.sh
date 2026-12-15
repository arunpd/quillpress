#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk && "$(xcode-select -p)" == /Library/Developer/CommandLineTools ]]; then
    export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi
swift build -c release --disable-sandbox --build-system native -j 6
export LOCAL_BINARY_DIR="$PWD/.build/release"
scripts/build_app_bundle.sh core
if [[ -d Sources/QuillPressPro ]]; then scripts/build_app_bundle.sh pro; fi
