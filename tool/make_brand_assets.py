"""يولّد أيقونة التطبيق وشعاره من رسم برمجي (بدون ملفات مصدر خارجية)."""
from PIL import Image, ImageDraw
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.abspath(os.path.join(OUT, ".."))
SS = 4  # supersampling

BG_TOP = (17, 26, 43)      # #111A2B surface
BG_BOTTOM = (8, 15, 28)    # داكن أعمق
CROSS = (226, 232, 240)    # #E2E8F0
ACCENT = (20, 184, 166)    # #14B8A6 primary
ACCENT_DARK = (13, 148, 136)


def rounded_gradient(size, radius_ratio=0.22):
    w = h = size * SS
    grad = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(h - 1, 1)
        grad.putpixel((0, y), tuple(
            int(BG_TOP[i] + (BG_BOTTOM[i] - BG_TOP[i]) * t) for i in range(3)))
    bg = grad.resize((w, h), Image.BILINEAR).convert("RGBA")
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, w - 1, h - 1], radius=int(w * radius_ratio), fill=255)
    bg.putalpha(mask)
    return bg


def cross_layer(size, color, thick_ratio=0.17, arm_ratio=0.30, radius_ratio=0.05):
    w = size * SS
    layer = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    t = int(w * thick_ratio)
    a = int(w * arm_ratio)
    c = w // 2
    r = int(w * radius_ratio)
    d.rounded_rectangle([c - t // 2, c - a, c + t // 2, c + a], radius=r, fill=color)
    d.rounded_rectangle([c - a, c - t // 2, c + a, c + t // 2], radius=r, fill=color)
    return layer


def build_icon(size=1024):
    img = rounded_gradient(size)
    # هالة خفيفة حول الصليب
    glow = cross_layer(size, ACCENT + (60,), thick_ratio=0.30, arm_ratio=0.36, radius_ratio=0.08)
    from PIL import ImageFilter
    glow = glow.filter(ImageFilter.GaussianBlur(radius=size * SS * 0.02))
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, cross_layer(size, CROSS))
    return img.resize((size, size), Image.LANCZOS)


def build_logo(size=512):
    """شعار للطباعة: صليب بلون العلامة على خلفية شفافة."""
    return cross_layer(
        size, ACCENT + (255,), thick_ratio=0.19, arm_ratio=0.32, radius_ratio=0.055
    ).resize((size, size), Image.LANCZOS)


def main():
    icon = build_icon(1024)
    os.makedirs(os.path.join(ROOT, "assets", "images"), exist_ok=True)
    icon_path = os.path.join(ROOT, "assets", "images", "app_icon.png")
    icon.save(icon_path, "PNG")

    logo = build_logo(512)
    logo_path = os.path.join(ROOT, "assets", "images", "logo.png")
    logo.save(logo_path, "PNG")

    # Windows .ico
    ico_path = os.path.join(ROOT, "windows", "runner", "resources", "app_icon.ico")
    icon.save(ico_path, "ICO",
              sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

    # macOS iconset
    mac_dir = os.path.join(ROOT, "macos", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    if os.path.isdir(mac_dir):
        for s in (16, 32, 64, 128, 256, 512, 1024):
            icon.resize((s, s), Image.LANCZOS).save(
                os.path.join(mac_dir, f"app_icon_{s}.png"), "PNG")

    # Linux: أيقونة 512 تُستخدم في حزم .desktop
    linux_dir = os.path.join(ROOT, "linux", "runner", "resources")
    if os.path.isdir(linux_dir):
        icon.resize((512, 512), Image.LANCZOS).save(
            os.path.join(linux_dir, "app_icon.png"), "PNG")

    for p in (icon_path, logo_path, ico_path):
        print(p, os.path.getsize(p))


if __name__ == "__main__":
    main()
