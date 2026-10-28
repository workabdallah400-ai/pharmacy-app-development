// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:typed_data';

void inspectFile(File file) {
  print(
    '\n================== ${file.uri.pathSegments.last} ==================',
  );
  final bytes = file.readAsBytesSync();
  final data = ByteData.sublistView(bytes);

  if (bytes.length < 64 || bytes[0] != 0x4D || bytes[1] != 0x5A) {
    print('Not a valid PE file');
    return;
  }

  final peOffset = data.getUint32(0x3C, Endian.little);
  if (peOffset + 24 > bytes.length) return;
  if (data.getUint32(peOffset, Endian.little) != 0x00004550) return; // 'PE\0\0'

  final numSections = data.getUint16(peOffset + 6, Endian.little);
  final optHeaderSize = data.getUint16(peOffset + 20, Endian.little);
  final optHeaderOffset = peOffset + 24;

  final magic = data.getUint16(optHeaderOffset, Endian.little);
  final is64 = magic == 0x20B;

  final importRvaOffset = optHeaderOffset + (is64 ? 120 : 104);
  final importRva = data.getUint32(importRvaOffset, Endian.little);
  final importSize = data.getUint32(importRvaOffset + 4, Endian.little);

  if (importRva == 0 || importSize == 0) {
    print('No imports');
    return;
  }

  final sectionHeadersOffset = optHeaderOffset + optHeaderSize;

  int rvaToOffset(int rva) {
    for (var i = 0; i < numSections; i++) {
      final secOffset = sectionHeadersOffset + i * 40;
      final virtSize = data.getUint32(secOffset + 8, Endian.little);
      final virtAddr = data.getUint32(secOffset + 12, Endian.little);
      final rawDataOffset = data.getUint32(secOffset + 20, Endian.little);
      if (rva >= virtAddr && rva < virtAddr + virtSize) {
        return rawDataOffset + (rva - virtAddr);
      }
    }
    return 0;
  }

  String readString(int offset) {
    final sb = StringBuffer();
    var cur = offset;
    while (cur < bytes.length && bytes[cur] != 0) {
      sb.writeCharCode(bytes[cur++]);
    }
    return sb.toString();
  }

  final importFileOffset = rvaToOffset(importRva);
  if (importFileOffset == 0) return;

  var descOffset = importFileOffset;
  final dllImports = <String, List<String>>{};

  while (true) {
    final originalFirstThunk = data.getUint32(descOffset, Endian.little);
    final nameRva = data.getUint32(descOffset + 12, Endian.little);
    final firstThunk = data.getUint32(descOffset + 16, Endian.little);
    if (nameRva == 0 && firstThunk == 0) break;

    final dllName = readString(rvaToOffset(nameRva));
    final thunkRva = originalFirstThunk != 0 ? originalFirstThunk : firstThunk;
    final thunkFileOffset = rvaToOffset(thunkRva);

    final funcs = <String>[];
    if (thunkFileOffset != 0) {
      var tOffset = thunkFileOffset;
      while (true) {
        final val = is64
            ? data.getUint64(tOffset, Endian.little)
            : data.getUint32(tOffset, Endian.little);
        if (val == 0) break;
        final isOrdinal = is64
            ? (val & 0x8000000000000000) != 0
            : (val & 0x80000000) != 0;
        if (!isOrdinal) {
          final hintNameOffset = rvaToOffset(val & 0x7FFFFFFF);
          if (hintNameOffset != 0 && hintNameOffset + 2 < bytes.length) {
            final funcName = readString(hintNameOffset + 2);
            funcs.add(funcName);
          }
        }
        tOffset += (is64 ? 8 : 4);
      }
    }
    dllImports[dllName] = funcs;
    descOffset += 20;
  }

  for (final entry in dllImports.entries) {
    print('  DLL: ${entry.key} (${entry.value.length} funcs)');
  }

  // Check known Win10-only functions
  final win10Known = {
    'GetDpiForWindow',
    'GetSystemMetricsForDpi',
    'SetProcessDpiAwarenessContext',
    'GetDpiForSystem',
    'PathCchCombineEx',
    'GetHostNameW',
    'RtlAddGrowableFunctionTable',
    'RtlDeleteGrowableFunctionTable',
  };

  for (final entry in dllImports.entries) {
    final found = entry.value.where(win10Known.contains).toList();
    if (found.isNotEmpty) {
      print('    -> Win10+ only functions in ${entry.key}: $found');
    }
  }
}

void main() {
  final dir = Directory('build/windows/x64/runner/Release');
  for (final f in dir.listSync().whereType<File>()) {
    if (f.path.endsWith('.exe') || f.path.endsWith('.dll')) {
      inspectFile(f);
    }
  }
}
