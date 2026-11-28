#!/bin/sh
# build-win-cross.sh: a Windows x86-64 build of the game, made on the Mac.
#
#   brew install llvm ninja cmake
#   xwin --accept-license splat --output /opt/xwin
#   export XWIN_DIR=/opt/xwin
#   tools/win/build-win-cross.sh
#
# It builds the game with Dawn from source, whose Direct3D 12 backend compiles
# once the Windows SDK headers are present (mingw's stop at
# DXProgrammableCapture.h). SDL is not built here: Aurora pins SDL 3.4.10 as a
# prebuilt Windows package (AURORA_SDL3_PROVIDER=package) and the game links
# SDL3.dll, the same library the Windows release ships.
#
# The result is a Windows binary, not a tested game: Wine offers Dawn no
# Direct3D 12 adapter and falls back to the null backend, so running it needs a
# Windows machine or VM. D3D12 shaders are compiled at runtime by
# dxcompiler.dll and dxil.dll, which the package must carry:
# tools/win/stage-win-cross.sh fetches them and gathers the folder.
set -eu

SRC=$(cd "$(dirname "$0")/../.." && pwd)
XWIN_DIR=${XWIN_DIR:-/opt/xwin}
WORK=${WORK:-$SRC/build-win-cross}
TOOLCHAIN="$SRC/tools/win/toolchain-xwin.cmake"

[ -d "$XWIN_DIR/crt" ] || { echo "set XWIN_DIR to an xwin splat output" >&2; exit 1; }
command -v ninja >/dev/null || { echo "brew install ninja" >&2; exit 1; }
command -v cmake >/dev/null || { echo "brew install cmake" >&2; exit 1; }

mkdir -p "$WORK"

# AURORA_CACHE_USE_ZSTD=OFF: the WebGPU pipeline cache is the only user of
# zstd, and a cross build has no zstd for Windows.
# AWK= (empty): libpng's pnglibconf generator is a program it compiles and runs
# while building. With AWK found it does that with the target compiler, whose
# output cannot run on the Mac; with none it uses scripts/pnglibconf.h.prebuilt,
# libpng's supported cross-compile path. An empty cache value stops
# find_program searching (any non-empty or NOTFOUND value would not).
cmake -S "$SRC" -B "$WORK/game" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" -DXWIN_DIR="$XWIN_DIR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DAURORA_SDL3_PROVIDER=package \
    -DAWK= \
    -DCMAKE_DISABLE_FIND_PACKAGE_fmt=ON -DCMAKE_DISABLE_FIND_PACKAGE_zstd=ON \
    -DAURORA_CACHE_USE_ZSTD=OFF \
    -DAURORA_DAWN_PROVIDER=vendor -DDAWN_BUILD_PROTOBUF=OFF \
    -DDAWN_BUILD_SAMPLES=OFF -DDAWN_BUILD_TESTS=OFF \
    -DTINT_BUILD_TESTS=OFF -DTINT_BUILD_CMD_TOOLS=OFF
ninja -C "$WORK/game" -j 8 EternalDarkness

echo
echo "binary: $WORK/game/EternalDarkness.exe"
echo "DLLs:   $WORK/game/_deps/dawn-build/webgpu_dawn.dll"
echo "        $WORK/game/_deps/sdl3_prebuilt-src/lib/x64/SDL3.dll"
echo "next:   tools/win/stage-win-cross.sh   (adds dxcompiler.dll and dxil.dll)"
