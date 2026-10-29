import 'dart:io';
import 'package:pharmacy_pos/core/security/hardware_id.dart';
import 'package:pharmacy_pos/core/security/license_codec.dart';

void main() async {
  final id = await HardwareId.getPrimaryId();
  final all = await HardwareId.getAllHardwareIds();
  final key = LicenseCodec.generateLifetimeKey(id);

  stdout.writeln('PRIMARY_MACHINE_ID: $id');
  stdout.writeln('FORMATTED_DISPLAY:  ${LicenseCodec.formatDisplay(id)}');
  stdout.writeln('LIFETIME_KEY:       $key');
  stdout.writeln('ALL_HARDWARE_IDS:   $all');
}
