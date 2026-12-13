#!/usr/bin/env bash
# tandem — chroma-key transparency for gpt-image-2 renders. The model cannot
# emit transparent backgrounds, so the image is generated on a flat key colour
# and this script turns that colour into a real alpha channel.
#
# Backends, best first:
#   python3 + Pillow  graded alpha ramp + edge despill (clean sprite edges)
#   ImageMagick       magick/convert -fuzz … -transparent (binary alpha, coarser)
#
# usage: chroma-strip.sh <input> <output> [key-colour] [tolerance]
#        chroma-strip.sh --check <file>
#   key-colour  '#rrggbb' hex, default '#00ff00' (use '#ff00ff' for green subjects)
#   tolerance   0-100, colour distance treated as background (default 12)
#   --check     verify <file> has an alpha channel that is actually used
# exit codes: 0 ok · 1 processing failure · 2 check failed (no usable alpha)
#             3 no backend available · 64 usage error

set -euo pipefail
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
. "$SCRIPT_DIR/_common.sh"

have_pillow() {
  command -v python3 >/dev/null 2>&1 && python3 -c 'import PIL.Image' >/dev/null 2>&1
}

# im_bin — prints 'magick' (IM7) or 'convert' (IM6), or nothing.
im_bin() {
  if command -v magick >/dev/null 2>&1; then printf 'magick'
  elif command -v convert >/dev/null 2>&1; then printf 'convert'
  fi
}

# --- check mode -------------------------------------------------------------
if [ "${1:-}" = "--check" ]; then
  [ $# -eq 2 ] || die "usage: chroma-strip.sh --check <file>" 64
  [ -f "$2" ] || die "file not found: $2" 64
  if have_pillow; then
    CS_IN="$2" python3 - <<'PY'
import os, sys
from PIL import Image
im = Image.open(os.environ["CS_IN"])
if "A" not in im.getbands():
    print(f"chroma-strip --check: FAIL — {os.environ['CS_IN']} has no alpha channel")
    sys.exit(2)
a = im.convert("RGBA").getchannel("A")
lo, hi = a.getextrema()
if lo == 255:
    print(f"chroma-strip --check: FAIL — alpha channel present but fully opaque")
    sys.exit(2)
n = im.size[0] * im.size[1]
print(f"chroma-strip --check: ok — {im.size[0]}x{im.size[1]}, "
      f"{a.histogram()[0] * 100 // max(n, 1)}% fully transparent, alpha range {lo}-{hi}")
PY
    exit $?
  fi
  IM="$(im_bin)"
  if [ -n "$IM" ]; then
    if [ "$IM" = "magick" ]; then INFO="$(magick identify -format '%[channels] %[opaque]' "$2" 2>/dev/null)"
    else INFO="$(identify -format '%[channels] %[opaque]' "$2" 2>/dev/null)"; fi
    case "$INFO" in
      *[Aa]lpha*[Ff]alse* | *rgba*[Ff]alse* | *srgba*[Ff]alse*)
        printf 'chroma-strip --check: ok — %s (%s)\n' "$2" "$INFO" ;;
      *)
        printf 'chroma-strip --check: FAIL — no usable alpha in %s (%s)\n' "$2" "$INFO"
        exit 2 ;;
    esac
    exit 0
  fi
  if command -v python3 >/dev/null 2>&1; then
    CS_IN="$2" python3 - <<'PY'
import os, struct, sys, zlib

path = os.environ["CS_IN"]
data = open(path, "rb").read()
if data[:8] != b"\x89PNG\r\n\x1a\n":
    print(f"chroma-strip --check: FAIL — {path} is not a PNG (no alpha channel verified)")
    sys.exit(2)
pos = 8
w = h = bd = ct = interlace = None
idat = bytearray()
has_trns = False
while pos + 8 <= len(data):
    length, ctype = struct.unpack(">I4s", data[pos:pos + 8])
    cdata = data[pos + 8:pos + 8 + length]
    if ctype == b"IHDR":
        w, h, bd, ct, _, _, interlace = struct.unpack(">IIBBBBB", cdata)
    elif ctype == b"IDAT":
        idat.extend(cdata)
    elif ctype == b"tRNS":
        has_trns = True
    pos += 12 + length
if ct not in (4, 6):
    if has_trns:
        print(f"chroma-strip --check: ok — {w}x{h}, PNG tRNS transparency chunk present (stdlib)")
        sys.exit(0)
    print(f"chroma-strip --check: FAIL — {path} has no alpha channel (PNG color_type={ct})")
    sys.exit(2)
if bd != 8 or interlace != 0:
    print(f"chroma-strip --check: ok — {w}x{h}, PNG alpha color_type={ct} (stdlib header)")
    sys.exit(0)
raw = zlib.decompress(bytes(idat))
bpp = 4 if ct == 6 else 2
stride = w * bpp
prev = bytearray(stride)
lo, hi = 255, 0
zero = 0
for y in range(h):
    base = y * (stride + 1)
    ftype = raw[base]
    row = bytearray(raw[base + 1:base + 1 + stride])
    if ftype == 1:
        for i in range(bpp, stride):
            row[i] = (row[i] + row[i - bpp]) & 0xFF
    elif ftype == 2:
        for i in range(stride):
            row[i] = (row[i] + prev[i]) & 0xFF
    elif ftype == 3:
        for i in range(stride):
            a = row[i - bpp] if i >= bpp else 0
            row[i] = (row[i] + ((a + prev[i]) >> 1)) & 0xFF
    elif ftype == 4:
        for i in range(stride):
            a = row[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            p = a + b - c
            pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
            pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
            row[i] = (row[i] + pr) & 0xFF
    prev = row
    for x in range(bpp - 1, stride, bpp):
        av = row[x]
        if av == 0:
            zero += 1
        if av < lo:
            lo = av
        if av > hi:
            hi = av
if lo == 255:
    print(f"chroma-strip --check: FAIL — alpha channel present but fully opaque")
    sys.exit(2)
n = w * h
print(f"chroma-strip --check: ok — {w}x{h}, {zero * 100 // max(n, 1)}% fully transparent, alpha range {lo}-{hi} (stdlib)")
PY
    exit $?
  fi
  die "no backend to check with — install Pillow (pip3 install Pillow), ImageMagick (brew install imagemagick) or python3" 3
fi

# --- strip mode -------------------------------------------------------------
[ $# -ge 2 ] || die "usage: chroma-strip.sh <input> <output> [key-colour] [tolerance]" 64
IN="$1" OUT="$2" KEY="${3:-#00ff00}" TOL="${4:-12}"
[ -f "$IN" ] || die "input not found: $IN" 64
case "$KEY" in
  '#'[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]) : ;;
  *) die "key colour must be '#rrggbb' hex, got: $KEY" 64 ;;
esac
case "$TOL" in
  '' | *[!0-9]*) die "tolerance must be an integer 0-100, got: $TOL" 64 ;;
esac
[ "$TOL" -le 100 ] || die "tolerance must be an integer 0-100, got: $TOL" 64

if have_pillow; then
  CS_IN="$IN" CS_OUT="$OUT" CS_KEY="$KEY" CS_TOL="$TOL" python3 - <<'PY'
import os
from PIL import Image, ImageChops

inp, outp = os.environ["CS_IN"], os.environ["CS_OUT"]
key = os.environ["CS_KEY"].lstrip("#")
tol = int(os.environ["CS_TOL"])
kr, kg, kb = (int(key[i:i + 2], 16) for i in (0, 2, 4))

img = Image.open(inp).convert("RGB")
# Chebyshev distance to the key colour, channel-wise in C (no numpy needed).
diff = ImageChops.difference(img, Image.new("RGB", img.size, (kr, kg, kb)))
dr, dg, db = diff.split()
dist = ImageChops.lighter(ImageChops.lighter(dr, dg), db)

# Alpha ramp: fully transparent up to t0, fully opaque from t1 — the gradient
# in between keeps anti-aliased sprite edges soft instead of jagged.
t0 = max(1, round(255 * tol / 100))
t1 = min(255, t0 + 60)
lut = [0 if v <= t0 else 255 if v >= t1 else round(255 * (v - t0) / (t1 - t0))
       for v in range(256)]
alpha = dist.point(lut)

# Despill: on non-opaque pixels (the matte edge), clamp the key's dominant
# channel to the max of the other two so borders lose the green/magenta tint.
r, g, b = img.split()
chans = {"r": (r, kr), "g": (g, kg), "b": (b, kb)}
dom = max(chans, key=lambda c: chans[c][1])
others = [c for c in "rgb" if c != dom]
clamped = ImageChops.darker(
    chans[dom][0],
    ImageChops.lighter(chans[others[0]][0], chans[others[1]][0]))
edge = alpha.point(lambda a: 255 if a < 255 else 0)
merged = {dom: Image.composite(clamped, chans[dom][0], edge),
          others[0]: chans[others[0]][0],
          others[1]: chans[others[1]][0]}
out = Image.merge("RGBA", (merged["r"], merged["g"], merged["b"], alpha))
out.save(outp)
n = out.size[0] * out.size[1]
print(f"chroma-strip: {outp} {out.size[0]}x{out.size[1]} — "
      f"{alpha.histogram()[0] * 100 // max(n, 1)}% fully transparent "
      f"(pillow: graded alpha + despill)")
PY
  exit 0
fi

IM="$(im_bin)"
[ -n "$IM" ] || die "no chroma-key backend — install Pillow (pip3 install Pillow) or ImageMagick (brew install imagemagick)" 3
"$IM" "$IN" -alpha set -fuzz "${TOL}%" -transparent "$KEY" "$OUT" \
  || die "ImageMagick failed stripping $KEY from $IN" 1
printf 'chroma-strip: %s (imagemagick: binary alpha, no despill — install Pillow for cleaner edges)\n' "$OUT"
