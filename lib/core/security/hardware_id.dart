import 'dart:io';

import 'license_codec.dart';

/// استخراج معرّف الجهاز (Hardware ID / MAC Address) للربط بالترخيص والتفعيل.
abstract final class HardwareId {
  static String? _cachedPrimary;
  static List<String>? _cachedAll;

  static String normalize(String input) => LicenseCodec.cleanMachineId(input);
  static String formatDisplay(String raw) => LicenseCodec.formatDisplay(raw);

  /// استخراج كود الجهاز الأساسي (أول ماك أدرس فيزيائي نشط).
  static Future<String> getPrimaryId() async {
    if (_cachedPrimary != null) return _cachedPrimary!;
    final all = await getAllHardwareIds();
    _cachedPrimary = all.isNotEmpty
        ? formatDisplay(all.first)
        : 'PH-DEFAULT-0001';
    return _cachedPrimary!;
  }

  /// استخراج كل معرّفات الجهاز المتاحة (جميع كروت الشبكة + GUID النظام).
  /// يُستخدم للتحقق بحيث لو اتصل الجهاز عبر Wi-Fi أو Ethernet يبقى مرخصاً.
  static Future<List<String>> getAllHardwareIds() async {
    if (_cachedAll != null && _cachedAll!.isNotEmpty) return _cachedAll!;
    final ids = <String>{};

    if (Platform.isWindows) {
      // 1. قراءة عناوين الماك عبر أمر getmac المدمج في جميع إصدارات ويندوز
      try {
        final res = await Process.run('getmac', ['/fo', 'csv', '/nh']);
        if (res.exitCode == 0 && res.stdout is String) {
          final lines = (res.stdout as String).split(RegExp(r'\r?\n'));
          for (final line in lines) {
            final parts = line.split(',');
            if (parts.isNotEmpty) {
              final rawMac = parts[0].replaceAll('"', '').trim();
              if (RegExp(
                r'^([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})$',
              ).hasMatch(rawMac)) {
                final clean = normalize(rawMac);
                if (clean.isNotEmpty && clean != '000000000000') {
                  ids.add(clean);
                }
              }
            }
          }
        }
      } catch (_) {}

      // 2. مرساة إضافية: Windows MachineGuid من السجل
      try {
        final regRes = await Process.run('reg', [
          'query',
          r'HKLM\SOFTWARE\Microsoft\Cryptography',
          '/v',
          'MachineGuid',
        ]);
        if (regRes.exitCode == 0 && regRes.stdout is String) {
          final match = RegExp(
            r'MachineGuid\s+REG_SZ\s+([A-Fa-f0-9\-]+)',
          ).firstMatch(regRes.stdout as String);
          if (match != null) {
            final guid = normalize(match.group(1)!);
            if (guid.isNotEmpty) ids.add(guid);
          }
        }
      } catch (_) {}
    } else if (Platform.isLinux) {
      try {
        final netDir = Directory('/sys/class/net');
        if (await netDir.exists()) {
          for (final ent in await netDir.list().toList()) {
            final addrFile = File('${ent.path}/address');
            if (await addrFile.exists()) {
              final content = (await addrFile.readAsString()).trim();
              final clean = normalize(content);
              if (clean.isNotEmpty && clean != '000000000000') {
                ids.add(clean);
              }
            }
          }
        }
      } catch (_) {}

      try {
        final mId = File('/etc/machine-id');
        if (await mId.exists()) {
          final clean = normalize(await mId.readAsString());
          if (clean.isNotEmpty) ids.add(clean);
        }
      } catch (_) {}
    } else if (Platform.isMacOS) {
      try {
        final res = await Process.run('ifconfig', ['en0']);
        if (res.exitCode == 0 && res.stdout is String) {
          final match = RegExp(
            r'ether\s+([0-9a-fA-F:]+)',
          ).firstMatch(res.stdout as String);
          if (match != null) {
            final clean = normalize(match.group(1)!);
            if (clean.isNotEmpty) ids.add(clean);
          }
        }
      } catch (_) {}
    }

    if (ids.isEmpty) {
      ids.add('STANDALONE-DEFAULT-ID');
    }

    _cachedAll = ids.toList();
    return _cachedAll!;
  }
}
