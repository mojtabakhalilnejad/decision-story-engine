import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:story_player/story_player.dart';

/// Asset name to bytes, or to null for an asset that is listed but broken.
class _Assets extends CachingAssetBundle {
  _Assets(this.assets);
  final Map<String, Uint8List?> assets;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final name in assets.keys)
          name: [
            {'asset': name},
          ],
      })!;
    }
    final bytes = assets[key];
    if (bytes == null) throw FlutterError('Unable to load asset');
    return ByteData.sublistView(bytes);
  }
}

/// The files of a sample pack as they would be bundled under [folder].
Map<String, Uint8List?> _pack(String id, {String? folder}) {
  final root = Directory('../../apps/prototype/assets/packs/$id');
  return {
    for (final file in root.listSync(recursive: true).whereType<File>())
      'assets/packs/${folder ?? id}${file.path.substring(root.path.length)}':
          file.readAsBytesSync(),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, String?>> load(Map<String, Uint8List?> assets) async => {
    for (final MapEntry(:key, :value) in (await loadBundledPacks(
      _Assets(assets),
    )).entries)
      key: value?.manifest.packId,
  };

  test('refuses a pack in a folder with another name', () async {
    expect(await load(_pack('sample_tea', folder: 'renamed')), {
      'renamed': null,
    });
  });

  test('two folders cannot give the same pack id', () async {
    for (final copy in ['a_copy', 'z_copy', 'sample_package']) {
      final loaded = await load({
        ..._pack('sample_tea', folder: copy),
        ..._pack('sample_tea'),
      });
      expect(loaded, {copy: null, 'sample_tea': 'sample_tea'});
    }
  });

  test('a pack that cannot be read does not hide the others', () async {
    for (final name in ['manifest.json', 'story.json']) {
      final loaded = await load({
        ..._pack('sample_package'),
        'assets/packs/sample_package/$name': null,
        ..._pack('sample_tea'),
      });
      expect(loaded, {'sample_package': null, 'sample_tea': 'sample_tea'});
    }
  });
}
