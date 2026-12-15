#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
clt=/Library/Developer/CommandLineTools
opts=()
if [[ "$(xcode-select -p)" == "$clt" ]]; then
    if [[ -z "${SDKROOT:-}" && -d "$clt/SDKs/MacOSX26.5.sdk" ]]; then export SDKROOT="$clt/SDKs/MacOSX26.5.sdk"; fi
    frameworks="$clt/Library/Developer/Frameworks"
    opts=(-Xswiftc "-F$frameworks" -Xswiftc -plugin-path -Xswiftc "$clt/usr/lib/swift/host/plugins/testing" -Xlinker -F -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$frameworks")
fi
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
swift test --disable-sandbox --build-system native -j 6 ${opts[@]+"${opts[@]}"} "$@"
