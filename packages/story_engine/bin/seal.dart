import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:story_engine/src/image_info.dart';

/// Fills the sizes and hashes of a pack's manifest from its files. It does not
/// judge the pack: run `validate` afterwards.
void main(List<String> arguments) {
  if (arguments.length != 1) {
    stderr.writeln('usage: dart run story_engine:seal <pack folder>');
    exitCode = 2;
    return;
  }
  final root = arguments.single;
  final file = File('$root/manifest.json');
  final manifest = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  Map<String, Object> stamp(Uint8List bytes) => {
    'bytes': bytes.length,
    'sha256': sha256.convert(bytes).toString(),
  };

  manifest['story'] = stamp(File('$root/story.json').readAsBytesSync());
  for (final item in manifest['media']! as List<Object?>) {
    final media = item! as Map<String, Object?>;
    final bytes = File('$root/${media['path']}').readAsBytesSync();
    final info = readImageInfo(bytes);
    if (info == null) {
      stderr.writeln('${media['path']}: not a still PNG or WebP');
      exitCode = 1;
      return;
    }
    media
      ..addAll(stamp(bytes))
      ..['width'] = info.width
      ..['height'] = info.height;
  }
  file.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
  );
}
