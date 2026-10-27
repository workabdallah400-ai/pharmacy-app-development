import 'dart:io';
import 'tool/inspect_pe.dart';

void main() {
  final bytes = File('build/windows/x64/runner/Release/flutter_windows.dll').readAsBytesSync();
  // inspect flutter_windows.dll and list all functions from KERNEL32, USER32, etc.
  inspectFile(File('build/windows/x64/runner/Release/flutter_windows.dll'));
}
