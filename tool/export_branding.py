"""Exports every platform icon from assets/branding/matriks.png. Requires Pillow.

The master was generated for this project with ImageGen. The language flags in
assets/flags are not exported here; they came from FlagCDN (w80 PNGs of tr, gb,
cn, es and ru).

Usage: python tool/export_branding.py
"""
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
master = Image.open(ROOT / 'assets/branding/matriks.png').convert('RGB')

def export(path, size, padding=0):
    canvas = Image.new('RGB', (size, size), '#111e32')
    inner = size - padding * 2
    canvas.paste(master.resize((inner, inner), Image.Resampling.LANCZOS), (padding, padding))
    canvas.save(ROOT / path)

def export_android_foreground(density, size):
    # An adaptive icon is a 108 dp canvas of which launchers show at most the
    # middle 72 dp. The master fills those 72 dp, which keeps the logo inside
    # the 66 dp circle that every mask shows. The navy background becomes
    # transparent; res/values/colors.xml supplies it as the background layer.
    alpha = master.getchannel('G').point(lambda g: max(0, min(255, (g - 60) * 255 // 140)))
    # Spreading the logo's colours outwards keeps navy out of its soft edges.
    logo = master.filter(ImageFilter.MaxFilter(9))
    logo.putalpha(alpha)
    canvas = Image.new('RGBA', (size * 108 // 48,) * 2)
    inner = size * 72 // 48
    canvas.paste(logo.resize((inner, inner), Image.Resampling.LANCZOS), ((canvas.width - inner) // 2,) * 2)
    canvas.save(ROOT / f'android/app/src/main/res/mipmap-{density}/ic_launcher_foreground.png', optimize=True)

for density, size in [('mdpi',48), ('hdpi',72), ('xhdpi',96), ('xxhdpi',144), ('xxxhdpi',192)]:
    export(f'android/app/src/main/res/mipmap-{density}/ic_launcher.png',size)
    export_android_foreground(density,size)
for item in json.loads((ROOT/'ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json').read_text())['images']:
    size = round(float(item['size'].split('x')[0]) * float(item['scale'][:-1]))
    export('ios/Runner/Assets.xcassets/AppIcon.appiconset/'+item['filename'],size)
def export_macos(size):
    # macOS shows the file as it is: the rounded tile and its margin are part of
    # the image. Apple's icon grid puts an 824 px tile on a 1024 px canvas.
    mask = Image.new('L', (2048, 2048))
    side = mask.width
    ImageDraw.Draw(mask).rounded_rectangle(
        (side * 100 // 1024, side * 100 // 1024, side * 924 // 1024, side * 924 // 1024),
        radius=side * 185 // 1024, fill=255)
    tile = Image.new('RGBA', mask.size)
    inner = side * 924 // 1024 - side * 100 // 1024
    tile.paste(master.resize((inner, inner), Image.Resampling.LANCZOS), (side * 100 // 1024,) * 2)
    tile.putalpha(mask)
    tile.resize((size, size), Image.Resampling.LANCZOS).save(
        ROOT / f'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{size}.png')

for size in [16,32,64,128,256,512,1024]:
    export_macos(size)
for size in [192,512]:
    export(f'web/icons/Icon-{size}.png',size)
    export(f'web/icons/Icon-maskable-{size}.png',size,round(size*.15))
export('web/favicon.png',32)
# In-app logo: shown at 32-48 logical px, so 192 px covers a 4x display
# without shipping the full-size master in the app bundle.
master.resize((192,192),Image.Resampling.LANCZOS).save(ROOT/'assets/branding/matriks_icon.png', optimize=True)
master.resize((256,256),Image.Resampling.LANCZOS).save(ROOT/'windows/runner/resources/app_icon.ico',sizes=[(16,16),(24,24),(32,32),(48,48),(64,64),(128,128),(256,256)])
print('Android, iOS, macOS, Windows, web and in-app icons exported.')
