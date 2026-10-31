import json
import os
import shutil
import urllib.request
import urllib.error
from upload_to_github import get_github_token

def upload_asset(upload_url_base, asset_path, asset_name, token, headers):
    file_size = os.path.getsize(asset_path)
    upload_url = f"{upload_url_base}?name={asset_name}"
    print(f"\n--- Uploading {asset_name} ({file_size / (1024*1024):.2f} MB) ---")

    with open(asset_path, 'rb') as f:
        file_bytes = f.read()

    upload_headers = {
        'Authorization': f'Bearer {token}',
        'User-Agent': 'PharmacyPOS-Publisher',
        'Content-Type': 'application/octet-stream',
        'Content-Length': str(len(file_bytes))
    }

    req_upload = urllib.request.Request(upload_url, data=file_bytes, headers=upload_headers, method='POST')
    with urllib.request.urlopen(req_upload) as resp:
        res = json.loads(resp.read().decode())
        print(f"Upload completed! Asset ID: {res['id']}, State: {res['state']}")
        print(f"Download URL: {res['browser_download_url']}")
        return res['browser_download_url']

def main():
    token = get_github_token()
    repo_owner = "workabdallah400-ai"
    repo_name = "pharmacy-pos-updates"
    
    version_file = r"installer\output\version.json"
    if not os.path.exists(version_file):
        version_file = r"E:\Application\version.json"
    with open(version_file, "r", encoding="utf-8") as vf:
        v_data = json.load(vf)
    tag_name = f"v{v_data['version']}"

    headers = {
        'Authorization': f'Bearer {token}',
        'User-Agent': 'PharmacyPOS-Publisher',
        'Accept': 'application/vnd.github.v3+json'
    }

    # Step 1: Copy to E:\Application
    files_to_upload = [
        (r"installer\redist\VisualCppRedist_AIO_x86_x64.exe", "VisualCppRedist_AIO_x86_x64.exe"),
        (r"installer\redist\vc_redist.x64.exe", "vc_redist.x64.exe"),
    ]

    for src, name in files_to_upload:
        if os.path.exists(r"E:\Application"):
            dest = os.path.join(r"E:\Application", name)
            shutil.copy2(src, dest)
            print(f"Copied {name} to E:\\Application\\")

    # Step 2: Get Release v1.4.14
    release_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/releases/tags/{tag_name}"
    req = urllib.request.Request(release_url, headers=headers)
    with urllib.request.urlopen(req) as resp:
        release = json.loads(resp.read().decode())
        print(f"Found release ID {release['id']} ({release['name']})")

    upload_url_base = release['upload_url'].split('{')[0]
    existing_assets = {a['name']: a['id'] for a in release.get('assets', [])}

    download_urls = {}
    for src, name in files_to_upload:
        if name in existing_assets:
            print(f"Asset {name} already exists (ID {existing_assets[name]}), deleting old version...")
            del_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/releases/assets/{existing_assets[name]}"
            req_del = urllib.request.Request(del_url, headers=headers, method='DELETE')
            with urllib.request.urlopen(req_del) as resp:
                print("Deleted.")

        url = upload_asset(upload_url_base, src, name, token, headers)
        download_urls[name] = url

    # Step 3: Update Release Body with description & links
    body_text = f"""تحديث نظام صيدليتي v1.4.14:
- حل نهائي وشامل لكافة دوال Windows 7 (GetSystemTimePreciseAsFileTime / CreateFile2 / CopyFile2 / GetCurrentThreadStackLimits).
- توافق كامل ومباشر مع أجهزة ويندوز 7 (64-bit).

---
### أدوات وحزم التشغيل الإضافية المرفقة لويندوز 7:
1. **[All-in-One Runtimes (VisualCppRedist_AIO_x86_x64.exe)]({download_urls.get('VisualCppRedist_AIO_x86_x64.exe')})**
   حزمة شاملة تثبّت كافة إصدارات Visual C++ ومكتبات التشغيل بضغطة زر واحدة صامتة لأي جهاز قديم.
2. **[Microsoft Visual C++ 2015-2022 x64 (vc_redist.x64.exe)]({download_urls.get('vc_redist.x64.exe')})**
   حزمة مايكروسوفت الأصلية الرسمية لبيئة Visual C++.
"""
    patch_payload = json.dumps({"body": body_text}).encode('utf-8')
    patch_req = urllib.request.Request(f"https://api.github.com/repos/{repo_owner}/{repo_name}/releases/{release['id']}", data=patch_payload, headers=headers, method='PATCH')
    with urllib.request.urlopen(patch_req) as resp:
        print("Release notes updated with runtime links!")

    print("\nSUCCESS! Both runtimes uploaded to GitHub Release v1.4.14.")

if __name__ == '__main__':
    main()
