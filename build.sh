#!/bin/bash
# Build TGLDmicJK.kext on macOS.
# Needs: Xcode command line tools (xcode-select --install), git, python3, internet access.
set -euo pipefail
cd "$(dirname "$0")"

WORK="${TMPDIR:-/tmp}/jkdmic-build"
mkdir -p "$WORK"

[ -d "$WORK/MacKernelSDK" ] || git clone --depth 1 https://github.com/acidanthera/MacKernelSDK "$WORK/MacKernelSDK"
# Lilu 1.7.2 sources: only the headers and plugin_start.cpp are used to build the plugin.
[ -d "$WORK/Lilu-src" ] || git clone --depth 1 --branch 1.7.2 https://github.com/acidanthera/Lilu "$WORK/Lilu-src"

make -C kext clean
make -C kext SDK="$WORK/MacKernelSDK" LILU="$WORK/Lilu-src/Lilu"

echo
echo "Built: $PWD/kext/build/TGLDmicJK.kext"
echo "Zip:   $PWD/kext/build/TGLDmicJK.kext.zip"
