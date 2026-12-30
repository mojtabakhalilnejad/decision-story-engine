import 'package:flutter/services.dart';
import 'package:story_engine/story_engine.dart';

const _root = 'assets/packs/';

/// Loads and checks every bundled pack. A pack that fails its checks is null
/// in the result, so one bad pack does not hide the others.
Future<Map<String, StoryPack?>> loadBundledPacks(AssetBundle bundle) async {
  final manifest = await AssetManifest.loadFromAssetBundle(bundle);
  final files = <String, Map<String, Uint8List>>{};
  for (final asset in manifest.listAssets()) {
    if (!asset.startsWith(_root)) continue;
    final path = asset.substring(_root.length);
    final slash = path.indexOf('/');
    if (slash < 0) continue;
    final data = await bundle.load(asset);
    files.putIfAbsent(path.substring(0, slash), () => {})[path.substring(
      slash + 1,
    )] = Uint8List.sublistView(
      data,
    );
  }
  return files.map((id, pack) => MapEntry(id, _tryLoad(pack)));
}

StoryPack? _tryLoad(Map<String, Uint8List> files) {
  try {
    return loadPack(files);
  } on PackFormatException {
    return null;
  }
}
