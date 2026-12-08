import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

/// Ahem's square glyphs cannot establish whether store prices fit a real phone.
Future<void> loadRealUiFont() async {
  // Headless Flutter has no automatic system font fallback. A real Unicode
  // face covers Latin/Cyrillic AND Chinese/Japanese/Korean, so those locales
  // are measured with actual glyphs rather than LastResort boxes.
  var font = File('/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
  if (!font.existsSync()) {
    final config =
        jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
            as Map;
    final entry = (config['packages'] as List).cast<Map>().firstWhere(
      (p) => p['name'] == 'flutter',
    );
    final root = Directory.fromUri(Uri.parse(entry['rootUri'] as String)).uri;
    font = File.fromUri(
      root.resolve(
        '../../bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      ),
    );
  }
  if (!font.existsSync()) throw StateError('Real UI font missing');
  await (FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync()))))
      .load();
}
