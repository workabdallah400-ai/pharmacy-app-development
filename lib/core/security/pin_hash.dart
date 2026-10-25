import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// أقل وأقصى طول لرقم الدخول (أرقام فقط).
const int pinMinLength = 4;
const int pinMaxLength = 8;

final RegExp _pinPattern = RegExp('^[0-9]{$pinMinLength,$pinMaxLength}\$');

bool isValidPinFormat(String pin) => _pinPattern.hasMatch(pin);

/// ملح عشوائي 16 بايت بصيغة hex.
String generatePinSalt([Random? random]) {
  final rnd = random ?? Random.secure();
  return List.generate(
    16,
    (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

/// بصمة الرقم السري: SHA-256 للملح + الرقم.
String hashPin(String pin, String salt) =>
    sha256.convert(utf8.encode('$salt::$pin')).toString();

/// مقارنة ثابتة الزمن تقريبًا لتفادي تسريب المعلومات بالتوقيت.
bool pinMatches({
  required String pin,
  required String salt,
  required String expectedHash,
}) {
  final actual = hashPin(pin, salt);
  if (actual.length != expectedHash.length) return false;
  var diff = 0;
  for (var i = 0; i < actual.length; i++) {
    diff |= actual.codeUnitAt(i) ^ expectedHash.codeUnitAt(i);
  }
  return diff == 0;
}
