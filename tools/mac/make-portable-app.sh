#!/bin/sh
# make-portable-app.sh [OUT.app]
# A double-clickable Mac app that contains this build: the game, its libraries,
# the European disc, the HD texture pack, menus, icon, and a copy of the
# current settings, memory card and saves. Nothing is uploaded.
#
# The other script, make-mac-app.sh, is the first-launch compiler. It does not
# contain the game. This one does.
set -e
SRC=$(cd "$(dirname "$0")/../.." && pwd)
ROOT=$(cd "$SRC/.." && pwd)
OUT=${1:-"$ROOT/dist/Eternal Darkness.app"}
BIN="$SRC/build-mac/EternalDarkness"
ISO="$ROOT/disc/GEDP01.iso"
MIN=13.0

if pgrep -f '[.]/build-mac/EternalDarkness' >/dev/null 2>&1; then
    echo "make-portable-app.sh: the game is running. Quit it before bundling so the save copy is the one just written." >&2
    exit 1
fi
[ -x "$BIN" ] || { echo "missing $BIN" >&2; exit 1; }
[ -f "$ISO" ] || { echo "missing $ISO" >&2; exit 1; }
[ -f "$SRC/generated/main.dol" ] || { echo "missing generated/main.dol" >&2; exit 1; }
[ -d "$SRC/textures" ] || { echo "missing textures/" >&2; exit 1; }

# Refuse a USA image if one was passed by mistake. The header game code is
# the first six bytes.
code=$(dd if="$ISO" bs=6 count=1 2>/dev/null)
[ "$code" = "GEDP01" ] || { echo "disc is '$code', want GEDP01" >&2; exit 1; }

rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Frameworks" "$OUT/Contents/Resources/dump" \
    "$OUT/Contents/Resources/generated"

cc -O2 -mmacosx-version-min=$MIN -o "$OUT/Contents/MacOS/EternalDarkness" \
    "$SRC/tools/mac/portable-main.c"
cp "$BIN" "$OUT/Contents/MacOS/game"

# Menus, fonts, icon. The pipeline seed lives in res/.
cp -cR "$SRC/res" "$OUT/Contents/Resources/res"
cp "$SRC/res/icon/AppIcon.icns" "$OUT/Contents/Resources/AppIcon.icns"

# Guest executable and the disc. dump/GEDP01.iso in the tree is a symlink;
# the file in the app is the image itself.
cp -c "$SRC/generated/main.dol" "$OUT/Contents/Resources/generated/main.dol"
cp -c "$ISO" "$OUT/Contents/Resources/dump/GEDP01.iso"

echo "copying texture pack..."
cp -cR "$SRC/textures" "$OUT/Contents/Resources/textures"

# Saves and settings travel with the app. The disc line is the copy inside
# the bundle, so moving the app does not point back at this checkout.
cp "$SRC/settings.ini" "$OUT/Contents/Resources/settings.ini"
python3 - "$OUT/Contents/Resources/settings.ini" << 'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
lines = p.read_text().splitlines(True)
out = []
for line in lines:
    if line.startswith("disc ="):
        out.append("disc = dump/GEDP01.iso\n")
    else:
        out.append(line)
p.write_text("".join(out))
PY
if [ -f "$SRC/ed-GEDP01-slot-a.dolcard" ]; then
    cp -c "$SRC/ed-GEDP01-slot-a.dolcard" "$OUT/Contents/Resources/ed-GEDP01-slot-a.dolcard"
fi
if [ -d "$SRC/saves" ]; then
    cp -cR "$SRC/saves" "$OUT/Contents/Resources/saves"
fi
if [ -d "$SRC/licenses" ]; then
    cp -cR "$SRC/licenses" "$OUT/Contents/Resources/licenses"
fi
if [ -f "$SRC/LICENSE" ]; then
    cp "$SRC/LICENSE" "$OUT/Contents/Resources/LICENSE"
fi

python3 - "$OUT/Contents/MacOS/game" "$OUT/Contents/Frameworks" "$SRC/build-mac" << 'PY'
import os, shutil, subprocess, sys
game, frameworks, build = sys.argv[1:]
os.makedirs(frameworks, exist_ok=True)
rpaths = [build, "/opt/homebrew/lib"]

def deps(path):
    out = subprocess.check_output(["otool", "-L", path], text=True)
    lines = []
    for line in out.splitlines()[1:]:
        item = line.strip().split(" ", 1)[0]
        if item.startswith("/System/") or item.startswith("/usr/lib/"):
            continue
        lines.append(item)
    return lines

def resolve(spec, owner):
    if spec.startswith("@rpath/"):
        name = spec.split("/", 1)[1]
        for root in rpaths:
            cand = os.path.join(root, name)
            if os.path.isfile(cand):
                return cand
        return None
    if spec.startswith("/"):
        return spec if os.path.isfile(spec) else None
    return None

queue = [game]
seen = set()
copied = {}  # absolute source -> dest basename
while queue:
    path = queue.pop()
    real = os.path.realpath(path)
    if real in seen:
        continue
    seen.add(real)
    for spec in deps(path):
        src = resolve(spec, path)
        if src is None:
            sys.exit(f"unresolved dependency {spec} of {path}")
        base = os.path.basename(spec) if spec.startswith("@rpath/") else os.path.basename(src)
        dest = os.path.join(frameworks, base)
        if base not in copied:
            shutil.copy2(src, dest, follow_symlinks=True)
            copied[base] = dest
            queue.append(dest)

def rewrite(path):
    for spec in deps(path):
        base = os.path.basename(spec) if not spec.startswith("/") else os.path.basename(spec)
        if spec.startswith("@rpath/"):
            base = spec.split("/", 1)[1]
        else:
            base = os.path.basename(spec)
        new = "@rpath/" + base
        if spec != new:
            subprocess.check_call(["install_name_tool", "-change", spec, new, path])
    if path != game:
        base = os.path.basename(path)
        subprocess.check_call(["install_name_tool", "-id", "@rpath/" + base, path])

rewrite(game)
for dest in copied.values():
    rewrite(dest)

# Drop absolute search paths so a machine without Homebrew still loads these.
listed = subprocess.check_output(["otool", "-l", game], text=True)
current = None
for line in listed.splitlines():
    if "cmd LC_RPATH" in line:
        current = "rpath"
    elif current == "rpath" and "path " in line:
        rpath = line.strip().split()[1]
        if rpath.startswith("/"):
            subprocess.check_call(["install_name_tool", "-delete_rpath", rpath, game])
        current = None
subprocess.check_call(["install_name_tool", "-add_rpath", "@executable_path/../Frameworks", game])

# Prove nothing outside the app or macOS remains.
bad = []
for path in [game, *copied.values()]:
    for spec in deps(path):
        if spec.startswith("@rpath/"):
            continue
        bad.append(f"{path}: {spec}")
if bad:
    sys.exit("still linked outside the app:\n" + "\n".join(bad))
print(f"libraries: {len(copied)}")
PY

VERSION="$(date +%Y%m%d%H%M)"
sed -e "s/@VERSION@/$VERSION/" -e "s/@MIN@/$MIN/" "$SRC/tools/mac/Info.plist.in" > "$OUT/Contents/Info.plist"

# Ad hoc, so the rewritten libraries are allowed to load. Not notarised.
find "$OUT/Contents/Frameworks" -name '*.dylib' -print0 | xargs -0 codesign --force --sign - >/dev/null
codesign --force --sign - "$OUT/Contents/MacOS/game"
codesign --force --sign - "$OUT/Contents/MacOS/EternalDarkness"
codesign --force --sign - "$OUT"
codesign --verify --deep --strict "$OUT"

echo "app: $OUT ($(du -sh "$OUT" | cut -f1))"
