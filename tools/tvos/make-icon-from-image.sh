#!/bin/sh
# make-icon-from-image.sh SOURCE.png
# One wide (about 16:9) piece of art into the tvOS brand assets the packager
# compiles: a 400x240 home-screen image stack and a 1280x768 App Store one,
# each in two layers (a darkened, slightly blurred back and the sharp art in
# front) so the icon still moves when it gains focus.
set -e
SRC_IN=$1
[ -f "$SRC_IN" ] || { echo "usage: $0 image.png" >&2; exit 1; }
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
B="$ROOT/res/icon/tvos/Assets.xcassets/App Icon & Top Shelf Image.brandassets"

# 5:3, crop the middle; the art is wider than that.
WIDTH=$(magick identify -format "%w" "$SRC_IN")
HEIGHT=$(magick identify -format "%h" "$SRC_IN")
CROPW=$(( HEIGHT * 5 / 3 ))
[ "$CROPW" -le "$WIDTH" ] || CROPW=$WIDTH
magick "$SRC_IN" -gravity center -crop ${CROPW}x${HEIGHT}+0+0 +repage /tmp/tvos-icon-crop.png

write_stack() { # folder w1 h1 w2 h2
    stack=$1; w1=$2; h1=$3; w2=$4; h2=$5
    dir="$B/$stack.imagestack"
    rm -rf "$dir"
    mkdir -p "$dir/Back.imagestacklayer/Content.imageset" "$dir/Front.imagestacklayer/Content.imageset"
    cat > "$dir/Contents.json" <<EOF
{
  "layers" : [
    { "filename" : "Front.imagestacklayer" },
    { "filename" : "Back.imagestacklayer" }
  ],
  "info" : { "version" : 1, "author" : "xcode" }
}
EOF
    for layer in Back Front; do
        cat > "$dir/$layer.imagestacklayer/Contents.json" <<EOF
{
  "info" : { "version" : 1, "author" : "xcode" }
}
EOF
        cat > "$dir/$layer.imagestacklayer/Content.imageset/Contents.json" <<EOF
{
  "images" : [
    { "filename" : "${layer}.png", "idiom" : "tv", "scale" : "1x" },
    { "filename" : "${layer}@2x.png", "idiom" : "tv", "scale" : "2x" }
  ],
  "info" : { "version" : 1, "author" : "xcode" }
}
EOF
    done
    # back: the art pushed back (darker, softer); front: the art itself.
    magick /tmp/tvos-icon-crop.png -resize ${w1}x${h1}! -modulate 78,110 -blur 0x1.2 \
        "$dir/Back.imagestacklayer/Content.imageset/Back.png"
    magick /tmp/tvos-icon-crop.png -resize ${w2}x${h2}! -modulate 78,110 -blur 0x2.4 \
        "$dir/Back.imagestacklayer/Content.imageset/Back@2x.png"
    magick /tmp/tvos-icon-crop.png -resize ${w1}x${h1}! \
        "$dir/Front.imagestacklayer/Content.imageset/Front.png"
    magick /tmp/tvos-icon-crop.png -resize ${w2}x${h2}! \
        "$dir/Front.imagestacklayer/Content.imageset/Front@2x.png"
}

write_stack "App Icon" 400 240 800 480
write_stack "App Icon - App Store" 1280 768 2560 1536
rm -f /tmp/tvos-icon-crop.png
echo "wrote $B"
