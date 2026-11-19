# App launcher icons

`favicon.svg` is the source of truth for the brand mark. `flutter_launcher_icons`
cannot read SVG, so the two PNGs beside it are **generated** — don't hand-edit
them, and regenerate whenever the logo changes.

| File | Purpose |
|---|---|
| `favicon.svg` | Source artwork (low-poly dolphin, 2178 × 1158.81, ~1.88:1) |
| `app_icon.png` | 1024², opaque white, mark at 96% width — iOS + legacy Android |
| `app_icon_foreground.png` | 1024², transparent, mark at 92% width — Android adaptive foreground |

## Why those two widths

The mark is **wide, not square**, so width is the only dimension that can carry
it: at a 60 px home-screen size a "contain" fit would leave it a stamp adrift in
white space. Hence 96% on the flat icon.

The adaptive foreground is sized differently because `flutter_launcher_icons`
wraps it in `android:inset="16%"` (see `mipmap-anydpi-v26/ic_launcher.xml`),
leaving the layer at 68%. Pre-shrinking to a "safe" 66% here would compound to
~45% of the final icon — visibly marooned inside the launcher circle. At 92%
the inset alone forms the safe zone: `0.92 × 0.68 ≈ 63%`, which sits just inside
the ~66% width a circular mask actually shows at its equator (where a wide mark
is widest). **Don't raise it much past 92%** or the tail and nose get clipped on
round-mask launchers.

## Regenerating

No SVG tooling is required beyond Chrome (headless renderer) and Pillow.

```bash
cd assets/icons
cat > /tmp/wrap.html <<'EOF'
<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;padding:0;background:transparent}
img{display:block;width:2400px}
</style></head><body><img src="favicon.svg"></body></html>
EOF
cp favicon.svg /tmp/
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --disable-gpu \
  --screenshot=/tmp/logo_hi.png --window-size=2400,1277 \
  --default-background-color=00000000 /tmp/wrap.html

python3 - <<'PY'
from PIL import Image
src = Image.open('/tmp/logo_hi.png').convert('RGBA'); src = src.crop(src.getbbox())
W, H = src.size; S = 1024
def compose(frac, bg):
    tw = int(S * frac); th = max(1, round(H * tw / W))
    c = Image.new('RGBA', (S, S), bg)
    c.alpha_composite(src.resize((tw, th), Image.LANCZOS), ((S-tw)//2, (S-th)//2))
    return c
compose(0.96, (255, 255, 255, 255)).convert('RGB').save('app_icon.png')
compose(0.92, (0, 0, 0, 0)).save('app_icon_foreground.png')
PY
```

Then, from the project root:

```bash
dart run flutter_launcher_icons
```

Config lives in `pubspec.yaml` under `flutter_launcher_icons:`. The generated
native files (`android/app/src/main/res/**`, `ios/Runner/Assets.xcassets/
AppIcon.appiconset/**`) are committed, so CI needs no icon step.

## Constraints worth keeping

- **iOS rejects alpha.** `app_icon.png` must stay opaque; `remove_alpha_ios: true`
  is a backstop, not a licence to ship a transparent source.
- **A launcher-icon change may not show on reinstall.** Android caches icons
  aggressively — `flutter clean`, then uninstall the app before reinstalling.
