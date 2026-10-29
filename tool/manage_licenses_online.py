import ctypes
import json
import base64
import os
import sys
import re
import urllib.request
import urllib.error
from ctypes import wintypes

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
    raise RuntimeError("لم يتم العثور على توكن GitHub في مدير بيانات الاعتماد لنظام ويندوز.")

def clean_machine_id(mid):
    if not mid:
        return ""
    cleaned = re.sub(r'[^A-Za-z0-9]', '', str(mid)).upper()
    if cleaned.startswith('PH') and len(cleaned) > 2:
        return 'PH-' + cleaned[2:]
    return 'PH-' + cleaned

def fetch_github_manifest(repo_owner, repo_name, headers):
    contents_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/contents/version.json"
    req = urllib.request.Request(contents_url, headers=headers)
    with urllib.request.urlopen(req) as resp:
        file_info = json.loads(resp.read().decode())
        content_bytes = base64.b64decode(file_info['content'])
        manifest = json.loads(content_bytes.decode('utf-8'))
        return manifest, file_info['sha']

def push_github_manifest(repo_owner, repo_name, headers, manifest, file_sha, commit_msg):
    contents_url = f"https://api.github.com/repos/{repo_owner}/{repo_name}/contents/version.json"
    json_str = json.dumps(manifest, indent=2, ensure_ascii=False)
    payload = {
        "message": commit_msg,
        "content": base64.b64encode(json_str.encode('utf-8')).decode('ascii'),
        "branch": "main",
        "sha": file_sha
    }
    req = urllib.request.Request(contents_url, data=json.dumps(payload).encode('utf-8'), headers=headers, method='PUT')
    with urllib.request.urlopen(req) as resp:
        res = json.loads(resp.read().decode())
        return res['commit']['sha']

def main():
    repo_owner = "workabdallah400-ai"
    repo_name = "pharmacy-pos-updates"

    print("=================================================================")
    print("      أداة المطور لإدارة وإلغاء تراخيص الأجهزة أونلاين سحابياً")
    print("               م/ عبد الله جميل — 01201395243")
    print("=================================================================\n")

    try:
        token = get_github_token()
    except Exception as e:
        print(f"❌ خطأ في تحميل بيانات الاعتماد: {e}")
        input("\nاضغط Enter للخروج...")
        return

    headers = {
        'Authorization': f'Bearer {token}',
        'User-Agent': 'PharmacyPOS-LicenseManager',
        'Accept': 'application/vnd.github.v3+json'
    }

    print("⏳ جاري الاتصال بسيرفر GitHub وقراءة بيانات التراخيص الحالية...")
    try:
        manifest, file_sha = fetch_github_manifest(repo_owner, repo_name, headers)
    except Exception as e:
        print(f"❌ فشل الاتصال بمستودع GitHub ({repo_owner}/{repo_name}): {e}")
        input("\nاضغط Enter للخروج...")
        return

    revoked_list = manifest.get('revoked_machines') or manifest.get('revoked_machine_ids') or []

    while True:
        print("\n-------------------------------------------------------------")
        print(f"الحالة الحالية: يوجد {len(revoked_list)} جهاز ملغى/محظور أونلاين.")
        print("1) 🚫 إلغاء ترخيص جهاز فوراً وقفل البرنامج عنده أونلاين (Revoke)")
        print("2) 🟢 فك حظر جهاز وإعادة السماح له بالتفعيل (Unban)")
        print("3) 📋 عرض قائمة الأجهزة الملغاة حالياً")
        print("4) 🚪 خروج")
        print("-------------------------------------------------------------")
        choice = input("اختر رقم العملية (1-4): ").strip()

        if choice == '1':
            target_id = input("\nأدخل كود الجهاز المراد إلغاؤه (مثال: PH-7CB2-7DC5-485B): ").strip()
            if not target_id:
                print("⚠️ لم يتم إدخال كود الجهاز.")
                continue

            cleaned = clean_machine_id(target_id)
            if cleaned in [clean_machine_id(x) for x in revoked_list]:
                print(f"ℹ️ الجهاز ({cleaned}) موجود بالفعل في قائمة الأجهزة الملغاة.")
                continue

            revoked_list.append(cleaned)
            manifest['revoked_machines'] = revoked_list
            manifest['revoked_machine_ids'] = revoked_list

            print(f"⏳ جاري نشر أمر الإلغاء على سيرفر GitHub للجهاز: {cleaned}...")
            try:
                commit_sha = push_github_manifest(
                    repo_owner, repo_name, headers, manifest, file_sha,
                    f"Revoke license for machine: {cleaned}"
                )
                # تحديث الـ SHA المحلي
                _, file_sha = fetch_github_manifest(repo_owner, repo_name, headers)

                # تحديث الملفات المحلية
                for p in [r"E:\Application\version.json", os.path.join("installer", "output", "version.json")]:
                    if os.path.exists(os.path.dirname(p)):
                        with open(p, 'w', encoding='utf-8') as f:
                            json.dump(manifest, f, indent=2, ensure_ascii=False)

                print("\n=============================================================")
                print(f"✅ تم بنجاح إلغاء ترخيص الجهاز ({cleaned}) أونلاين 100%!")
                print("• إذا كان العميل فاتحاً للبرنامج: سيتم إغلاق البرنامج عنده فوراً وقفل الشاشة.")
                print("• وإذا حاول فتح البرنامج: ستظهر له شاشة القفل مع زر للتواصل معك عبر واتساب.")
                print("=============================================================")
            except Exception as e:
                print(f"❌ فشل تحديث السيرفر: {e}")

        elif choice == '2':
            if not revoked_list:
                print("ℹ️ لا توجد أجهزة محظورة حالياً.")
                continue

            print("\nالأجهزة المحظورة حالياً:")
            for i, mid in enumerate(revoked_list, 1):
                print(f"  {i}. {mid}")

            unban_input = input("\nأدخل كود الجهاز لفك حظره (أو رقم الترتيب): ").strip()
            removed = None
            if unban_input.isdigit() and 1 <= int(unban_input) <= len(revoked_list):
                removed = revoked_list.pop(int(unban_input) - 1)
            else:
                cleaned = clean_machine_id(unban_input)
                matched = [x for x in revoked_list if clean_machine_id(x) == cleaned]
                if matched:
                    revoked_list.remove(matched[0])
                    removed = matched[0]

            if not removed:
                print("⚠️ لم يتم العثور على الجهاز المحدد في القائمة.")
                continue

            manifest['revoked_machines'] = revoked_list
            manifest['revoked_machine_ids'] = revoked_list

            print(f"⏳ جاري تحديث السيرفر وفك حظر الجهاز: {removed}...")
            try:
                push_github_manifest(
                    repo_owner, repo_name, headers, manifest, file_sha,
                    f"Unban/Restore license for machine: {removed}"
                )
                _, file_sha = fetch_github_manifest(repo_owner, repo_name, headers)
                print(f"✅ تم فك حظر الجهاز ({removed}) بنجاح! يمكن للعميل تفعيله الآن.")
            except Exception as e:
                print(f"❌ فشل التحديث: {e}")

        elif choice == '3':
            if not revoked_list:
                print("\nℹ️ لا توجد أي أجهزة محظورة حالياً. جميع التراخيص المعتمدة تعمل بشكل طبيعي.")
            else:
                print(f"\n📋 قائمة الأجهزة المحظورة والملغاة حالياً ({len(revoked_list)} جهاز):")
                for i, mid in enumerate(revoked_list, 1):
                    print(f"  {i}. {mid}")

        elif choice == '4':
            print("مع السلامة!")
            break
        else:
            print("⚠️ خيار غير صالح، يرجى الاختيار من 1 إلى 4.")

if __name__ == '__main__':
    main()
