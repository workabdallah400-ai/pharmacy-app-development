import urllib.request
import urllib.parse
import json
import os
import re
import time

drugs = [
    ("بانادول اكسترا", "panadol_extra.jpg"),
    ("بانادول", "panadol.jpg"),
    ("كتافلام", "cataflam.jpg"),
    ("أوجمنتين", "augmentin.jpg"),
    ("كونكور", "concor.jpg"),
    ("جلوكوفاج", "glucophage.jpg"),
    ("سي ريتارد", "c_retard.jpg"),
    ("بروسبان", "prospan.jpg"),
    ("أنتينال", "antinal.jpg"),
    ("ميبو", "mebo.jpg"),
    ("كونجستال", "congestal.jpg"),
    ("1 2 3 وان تو ثري", "1_2_3.jpg"),
    ("فلورست", "flurest.jpg"),
    ("كومتركس", "comtrex.jpg"),
    ("بروفين 400", "brufen.jpg"),
    ("كيتوفان", "ketofan.jpg"),
    ("فولتارين", "voltaren.jpg"),
    ("ألفينترن", "alphintern.jpg"),
    ("أمبيزيم", "ambezim.jpg"),
    ("فلاجيل", "flagyl.jpg"),
    ("زيرتك", "zyrtec.jpg"),
    ("تلفاست", "telfast.jpg"),
    ("هاي بيوتك", "hibiotic.jpg"),
    ("كيرام", "curam.jpg"),
    ("أوميز", "omez.jpg"),
    ("كونترولوك", "controloc.jpg"),
    ("نيكسيوم", "nexium.jpg"),
    ("جافيسكون", "gaviscon.jpg"),
    ("موتيليوم", "motilium.jpg"),
    ("بريمبران", "primperan.jpg"),
    ("ميلجا", "milga.jpg"),
    ("نيوروبيون", "neurobion.jpg"),
    ("فيروترون", "ferrotron.jpg"),
    ("أوستيوكير", "osteocare.jpg"),
    ("أوترفين", "otrivin.jpg"),
    ("تيراميسين", "terramycin.jpg"),
    ("فيوسيدين", "fucidin.jpg"),
    ("كيناكومب", "kenacomb.jpg"),
    ("بيتادين", "betadine.jpg"),
    ("ستربسلز", "strepsils.jpg"),
]

out_dir = os.path.join(os.path.dirname(os.path.dirname(__file__)), "assets", "images", "drugs")
os.makedirs(out_dir, exist_ok=True)

headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept-Language': 'ar,en;q=0.9',
}

manifest = {}

for name, filename in drugs:
    target_path = os.path.join(out_dir, filename)
    if os.path.exists(target_path) and os.path.getsize(target_path) > 1000:
        print(f"Already exists: {filename}")
        manifest[name] = filename
        continue

    print(f"Searching image for: {name}...")
    try:
        url = f"https://www.bing.com/images/search?q={urllib.parse.quote(name + ' دوا')}&form=HDRSC2&first=1"
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=8) as resp:
            html = resp.read().decode('utf-8', errors='ignore')
            murls = re.findall(r'&quot;murl&quot;:&quot;(https?://[^&"]+?)&quot;', html)
            if not murls:
                print(f"  No image found for {name}")
                continue
            
            img_url = murls[0]
            # quote non-ascii characters in URL if any
            clean_img_url = urllib.parse.quote(img_url, safe=':/?&=#%+-~_*')
            # download image
            img_req = urllib.request.Request(clean_img_url, headers=headers)
            with urllib.request.urlopen(img_req, timeout=10) as img_resp:
                img_bytes = img_resp.read()
                if len(img_bytes) > 1000:
                    with open(target_path, 'wb') as f:
                        f.write(img_bytes)
                    print(f"  Downloaded: {filename} ({len(img_bytes)} bytes)")
                    manifest[name] = filename
                else:
                    print(f"  Image too small for {name}")
    except Exception as e:
        print(f"  Failed for {name}: {e}")
    time.sleep(0.3)

# Save manifest mapping
manifest_path = os.path.join(out_dir, "drugs_index.json")
with open(manifest_path, 'w', encoding='utf-8') as f:
    json.dump(manifest, f, ensure_ascii=False, indent=2)

print(f"\nDone! Saved {len(manifest)} images in {out_dir}")
