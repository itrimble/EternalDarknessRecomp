#!/bin/sh
# build-in-container.sh [OUT_DIR]: build the Linux x86-64 binary inside a
# container whose glibc is old enough for SteamOS, and copy the result and the
# two libraries it needs into OUT_DIR (default: build/deck-linux).
#
# Why a container: SteamOS 3.7 reports glibc 2.43. A binary built on a current
# Arch host asks for 2.44 and will not load on the Deck, which looks like a
# missing-library error. Ubuntu 24.04 carries glibc 2.39, and the project's
# prebuilt Dawn is linked against 2.38, so both are satisfied. Verified on the
# Deck at 1280x800: the game runs at 60 fps under gamescope.
#
# Needs podman or docker on the host. The container is kept (not removed) so a
# second build is a re-run of ninja rather than a fresh apt.
set -e

HERE=$(dirname "$(readlink -f "$0")")
SRC=$(cd "$HERE/../.." && pwd)
ROOT=$(dirname "$SRC")
OUT=${1:-$ROOT/build/deck-linux}
NAME=${ED_CONTAINER:-ed-deck-build}
IMAGE=${ED_IMAGE:-docker.io/library/ubuntu:24.04}

RUNTIME=podman
command -v podman >/dev/null 2>&1 || RUNTIME=docker

# SDL3's own checks want the X11 and input headers even though the game runs on
# Wayland; librmlui needs freetype/png; Dawn wants vulkan headers at build time.
APT="build-essential cmake ninja-build pkg-config git python3 \
     libwayland-dev libxkbcommon-dev libvulkan-dev \
     libx11-dev libxrandr-dev libxi-dev libxext-dev libxcursor-dev \
     libxinerama-dev libxfixes-dev libxtst-dev libxss-dev \
     libdbus-1-dev libudev-dev libgl1-mesa-dev libegl1-mesa-dev \
     libasound2-dev libpulse-dev libfreetype-dev zlib1g-dev libpng-dev"

mkdir -p "$ROOT/build/deck-build"
echo "== container ($NAME) from $IMAGE"
if ! $RUNTIME container exists "$NAME" 2>/dev/null; then
    $RUNTIME run -d --name "$NAME" -v "$SRC:/w:z" -v "$ROOT/build/deck-build:/b:z" "$IMAGE" sleep infinity
    $RUNTIME exec "$NAME" sh -c "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $APT"
fi

echo "== configure"
$RUNTIME exec "$NAME" sh -c 'cmake -S /w -B /b -G Ninja -DCMAKE_BUILD_TYPE=Release'

echo "== build"
$RUNTIME exec "$NAME" sh -c 'ninja -C /b -j 32 EternalDarkness'

echo "== collect"
mkdir -p "$OUT/lib"
cp "$ROOT/build/deck-build/EternalDarkness" "$OUT/"
# Every library the binary resolves inside the container's build tree: the
# project's own RmlUi, and the fetched dependencies (fmt, abseil) which SteamOS
# does not carry. System libraries are left to the host.
rm -rf "$ROOT/build/deck-build/outlib"
mkdir -p "$ROOT/build/deck-build/outlib"
$RUNTIME exec "$NAME" sh -c 'ldd /b/EternalDarkness | awk "\$2==\"=>\" {print \$3}" | grep "^/b/" | while read l; do cp -L "$l" /b/outlib/; done'
cp -L "$ROOT/build/deck-build/outlib/"*.so* "$OUT/lib/" 2>/dev/null || true
printf 'Run with: LD_LIBRARY_PATH=$PWD/lib ./EternalDarkness main.dol --iso <disc> --card <card> --no-launcher\nPlay it in Game Mode on a Deck; Desktop Mode throttles an unfocused window to 20 fps.\n' > "$OUT/RUN.txt"
echo "== done: $OUT"
$RUNTIME exec "$NAME" sh -c 'ldd --version | head -1'
