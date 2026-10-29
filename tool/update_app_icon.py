import os
from PIL import Image, ImageDraw

def make_app_icons():
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    src_path = r"C:\Users\abdal\.gemini\antigravity\brain\79d0b612-9925-403b-9a08-e7d89207d222\test_icon_cut.png"
    
    if not os.path.exists(src_path):
        print(f"Error: {src_path} not found")
        return
        
    icon_1024 = Image.open(src_path).convert("RGBA")
    
    # 1. assets/images/app_icon.png
    assets_dir = os.path.join(root, "assets", "images")
    os.makedirs(assets_dir, exist_ok=True)
    app_icon_png = os.path.join(assets_dir, "app_icon.png")
    icon_1024.save(app_icon_png, "PNG")
    print("Saved:", app_icon_png)
    
    # 2. assets/images/logo.png
    logo_512 = icon_1024.resize((512, 512), Image.LANCZOS)
    logo_png = os.path.join(assets_dir, "logo.png")
    logo_512.save(logo_png, "PNG")
    print("Saved:", logo_png)
    
    # 3. windows/runner/resources/app_icon.ico
    win_res_dir = os.path.join(root, "windows", "runner", "resources")
    os.makedirs(win_res_dir, exist_ok=True)
    app_icon_ico = os.path.join(win_res_dir, "app_icon.ico")
    icon_1024.save(
        app_icon_ico,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    )
    print("Saved:", app_icon_ico, f"({os.path.getsize(app_icon_ico)} bytes)")
    
    # 4. macOS iconset if exists
    mac_dir = os.path.join(root, "macos", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    if os.path.isdir(mac_dir):
        for s in (16, 32, 64, 128, 256, 512, 1024):
            icon_1024.resize((s, s), Image.LANCZOS).save(
                os.path.join(mac_dir, f"app_icon_{s}.png"), "PNG"
            )
        print("Updated macOS AppIcon set")
        
    # 5. Linux icon if exists
    linux_dir = os.path.join(root, "linux", "runner", "resources")
    if os.path.isdir(linux_dir):
        icon_1024.resize((512, 512), Image.LANCZOS).save(
            os.path.join(linux_dir, "app_icon.png"), "PNG"
        )
        print("Updated Linux icon")

if __name__ == "__main__":
    make_app_icons()
