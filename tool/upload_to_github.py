import ctypes
import json
import base64
import os
import sys
import hashlib
import urllib.request
import urllib.error
from ctypes import wintypes

# Windows Credential Manager Reader
advapi32 = ctypes.windll.advapi32

class CREDENTIAL(ctypes.Structure):
    _fields_ = [
        ('Flags', wintypes.DWORD),
        ('Type', wintypes.DWORD),
        ('TargetName', wintypes.LPWSTR),
        ('Comment', wintypes.LPWSTR),
        ('LastWritten', wintypes.FILETIME),
        ('CredentialBlobSize', wintypes.DWORD),
        ('CredentialBlob', ctypes.POINTER(ctypes.c_byte)),
        ('Persist', wintypes.DWORD),
        ('AttributeCount', wintypes.DWORD),
        ('Attributes', ctypes.c_void_p),
        ('TargetAlias', wintypes.LPWSTR),
        ('UserName', wintypes.LPWSTR),
    ]

def get_github_token():
    for target in ['git:https://github.com', 'git:https://x-access-token@github.com']:
        pcred = ctypes.POINTER(CREDENTIAL)()
        if advapi32.CredReadW(target, 1, 0, ctypes.byref(pcred)):
            cred = pcred.contents
            blob = ctypes.string_at(cred.CredentialBlob, cred.CredentialBlobSize)
            text = blob.decode('utf-16-le', errors='ignore') if b'\x00' in blob else blob.decode('utf-8', errors='ignore')
            advapi32.CredFree(pcred)
            token = text.strip('\x00').strip()
            if token.startswith('gh'):
                return token
    raise RuntimeError("GitHub token not found in Windows Credential Manager.")

def main():
    repo_owner = "workabdallah400-ai"
    repo_name = "pharmacy-pos-updates"
    version_file = r"installer\output\version.json"
    if not os.path.exists(version_file):
        version_file = r"E:\Application\version.json"

    if not os.path.exists(version_file):
        raise FileNotFoundError(f"Missing {version_file}")

    with open(version_file, 'r', encoding='utf-8') as f:
        manifest_data = json.load(f)

    version = manifest_data['version']
    tag_name = f"v{version}"
    asset_name = f"PharmacyPOS-Setup-{version}.exe"
    asset_file = os.path.join(r"E:\Application", asset_name)

    if not os.path.exists(asset_file):
        # Fallback to installer\output
        alt_asset = os.path.join("installer", "output", asset_name)
        if os.path.exists(alt_asset):
            asset_file = alt_asset
        else:
            raise FileNotFoundError(f"Missing installer: {asset_file}")

    print(f"Reading GitHub token for {repo_owner}...")
    token = get_github_token()
    print("GitHub token loaded successfully.")

    headers = {
        'Authorization': f'Bearer {token}',
        'User-Agent': 'PharmacyPOS-Publisher',
        'Accept': 'application/vnd.github.v3+json'
    }

    # Step 1: Ensure sha256 and size in version.json match actual file
    print(f"\n--- Step 1: Checking {asset_file} ---")
    file_size = os.path.getsize(asset_file)
    with open(asset_file, 'rb') as f:
        file_sha256 = hashlib.sha256(f.read()).hexdigest()

    manifest_data['file_size_bytes'] = file_size
    manifest_data['sha256'] = file_sha256
    manifest_data['download_url'] = f"https://github.com/{repo_owner}/{repo_name}/releases/download/{tag_name}/{asset_name}"

    manifest_json = json.dumps(manifest_data, indent=2, ensure_ascii=False)
    with open(version_file, 'w', encoding='utf-8') as f:
        f.write(manifest_json)
    print(f"Updated {version_file} -> Version {version}, Size: {file_size}, SHA256: {file_sha256}")

    # Step 2: Get or create Release
    print(f"\n--- Step 2: Checking release {tag_name} ---")
    release_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/releases/tags/{tag_name}"
    req = urllib.request.Request(release_url, headers=headers)
    release = None
    try:
        with urllib.request.urlopen(req) as resp:
            release = json.loads(resp.read().decode())
            print(f"Found existing release ID {release['id']} ({release['name']})")
    except urllib.error.HTTPError as e:
        if e.code == 404:
            print(f"Release {tag_name} not found, creating new release...")
            create_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/releases"
            payload = json.dumps({
                "tag_name": tag_name,
                "name": f"Pharmacy POS v{version}",
                "body": manifest_data.get('release_notes', f"تحديث نظام صيدليتي v{version}"),
                "draft": False,
                "prerelease": False
            }).encode('utf-8')
            req_create = urllib.request.Request(create_url, data=payload, headers=headers, method='POST')
            with urllib.request.urlopen(req_create) as resp:
                release = json.loads(resp.read().decode())
                print(f"Created new release ID {release['id']} ({tag_name})")
        else:
            raise

    # Step 3: Handle existing assets with same name
    existing_assets = release.get('assets', [])
    for asset in existing_assets:
        if asset['name'] == asset_name:
            print(f"Found existing asset {asset_name} (ID: {asset['id']}, Size: {asset['size']}). Deleting old asset...")
            del_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/releases/assets/{asset['id']}"
            req_del = urllib.request.Request(del_url, headers=headers, method='DELETE')
            with urllib.request.urlopen(req_del) as resp:
                print("Old asset deleted successfully.")

    # Step 4: Upload asset
    upload_url_base = release['upload_url'].split('{')[0]
    upload_url = f"{upload_url_base}?name={asset_name}"
    print(f"\n--- Step 4: Uploading {asset_file} ({file_size / (1024*1024):.2f} MB) ---")

    with open(asset_file, 'rb') as f:
        file_bytes = f.read()

    upload_headers = {
        'Authorization': f'Bearer {token}',
        'User-Agent': 'PharmacyPOS-Publisher',
        'Content-Type': 'application/octet-stream',
        'Content-Length': str(len(file_bytes))
    }

    req_upload = urllib.request.Request(upload_url, data=file_bytes, headers=upload_headers, method='POST')
    with urllib.request.urlopen(req_upload) as resp:
        uploaded_asset = json.loads(resp.read().decode())
        print(f"Upload completed! Asset ID: {uploaded_asset['id']}, State: {uploaded_asset['state']}")
        print(f"Download URL: {uploaded_asset['browser_download_url']}")

    # Step 5: Update version.json on main branch in repo
    print(f"\n--- Step 5: Updating version.json in repo main branch ---")
    contents_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/contents/version.json"
    req_file = urllib.request.Request(contents_url, headers=headers)
    file_sha = None
    try:
        with urllib.request.urlopen(req_file) as resp:
            file_info = json.loads(resp.read().decode())
            file_sha = file_info['sha']
            print(f"Current file sha on GitHub: {file_sha}")
    except urllib.error.HTTPError as e:
        if e.code != 404:
            raise

    put_payload = {
        "message": f"Release v{version}: auto-updater manifest",
        "content": base64.b64encode(manifest_json.encode('utf-8')).decode('ascii'),
        "branch": "main"
    }
    if file_sha:
        put_payload["sha"] = file_sha

    req_put = urllib.request.Request(contents_url, data=json.dumps(put_payload).encode('utf-8'), headers=headers, method='PUT')
    with urllib.request.urlopen(req_put) as resp:
        commit_info = json.loads(resp.read().decode())
        print(f"Successfully committed version.json! Commit SHA: {commit_info['commit']['sha'][:7]}")

    print("\n=======================================================")
    print(f"SUCCESS: Update v{version} is now fully live on GitHub!")
    print(f"Manifest URL: https://raw.githubusercontent.com/{repo_owner}/{repo_name}/main/version.json")
    print(f"Installer URL: {manifest_data['download_url']}")
    print("=======================================================")

if __name__ == '__main__':
    main()
