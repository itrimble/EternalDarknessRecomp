#!/bin/sh
# build-win-cross.sh: a Windows x86-64 build of the game, made on the Mac.
#
#   brew install llvm ninja cmake
#   xwin --accept-license splat --output /opt/xwin
#   export XWIN_DIR=/opt/xwin
#   tools/win/build-win-cross.sh
#
# It builds SDL 3.4.20 for the MSVC ABI first (the mingw DLL is a different ABI
# and cannot be linked), then the game with Dawn from source, whose Direct3D 12
# backend compiles once the Windows SDK headers are present.
#
# The result is a Windows binary, not a tested game: Wine offers Dawn no
# Direct3D 12 adapter and falls back to the null backend, so running it needs a
# Windows machine or VM.
set -eu

SRC=$(cd "$(dirname "$0")/../.." && pwd)
XWIN_DIR=${XWIN_DIR:-/opt/xwin}
WORK=${WORK:-$SRC/build-win-cross}
SDL_VER=3.4.20

[ -d "$XWIN_DIR/crt" ] || { echo "set XWIN_DIR to an xwin splat output" >&2; exit 1; }
command -v ninja >/dev/null || { echo "brew install ninja" >&2; exit 1; }
command -v cmake >/dev/null || { echo "brew install cmake" >&2; exit 1; }

mkdir -p "$WORK"
TOOLCHAIN="$SRC/tools/win/toolchain-xwin.cmake"

# 1. SDL for the MSVC ABI.
if [ ! -f "$WORK/sdl/install/lib/SDL3-static.lib" ]; then
    [ -f "$WORK/SDL3-$SDL_VER.tar.gz" ] || \
        curl -fsSL -o "$WORK/SDL3-$SDL_VER.tar.gz" \
            "https://github.com/libsdl-org/SDL/releases/download/release-$SDL_VER/SDL3-$SDL_VER.tar.gz"
    [ -d "$WORK/SDL3-$SDL_VER" ] || tar xzf "$WORK/SDL3-$SDL_VER.tar.gz" -C "$WORK"
    cmake -S "$WORK/SDL3-$SDL_VER" -B "$WORK/sdl" -G Ninja \
        -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" -DXWIN_DIR="$XWIN_DIR" \
        -DCMAKE_BUILD_TYPE=Release -DSDL_SHARED=OFF -DSDL_STATIC=ON \
        -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF \
        -DCMAKE_INSTALL_PREFIX="$WORK/sdl/install"
    ninja -C "$WORK/sdl" -j 8
    ninja -C "$WORK/sdl" install
fi

# 2. The game.
cmake -S "$SRC" -B "$WORK/game" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" -DXWIN_DIR="$XWIN_DIR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DSDL3_DIR="$WORK/sdl/install/lib/cmake/SDL3" \
    -DCMAKE_DISABLE_FIND_PACKAGE_fmt=ON -DCMAKE_DISABLE_FIND_PACKAGE_zstd=ON \
    -DAURORA_DAWN_PROVIDER=vendor -DDAWN_BUILD_PROTOBUF=OFF \
    -DDAWN_BUILD_SAMPLES=OFF -DDAWN_BUILD_TESTS=OFF \
    -DTINT_BUILD_TESTS=OFF -DTINT_BUILD_CMD_TOOLS=OFF
ninja -C "$WORK/game" -j 8 EternalDarkness

echo
echo "binary: $WORK/game/EternalDarkness.exe"
echo "next:   tools/win/stage-win-build.bat on a Windows machine, or copy the exe"
echo "        and the SDL/Dawn DLLs next to play.bat"
