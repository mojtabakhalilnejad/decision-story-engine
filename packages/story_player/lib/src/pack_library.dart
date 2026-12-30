import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:story_engine/story_engine.dart';

const _root = 'assets/packs/';

/// Loads and checks every bundled pack. A pack that cannot be read or fails its
/// checks is null in the result, so one bad pack does not hide the others.
///
/// Saves are kept by pack id. The folder must therefore carry the id of its
/// pack, which also means that no two loaded packs can share one.
Future<Map<String, StoryPack?>> loadBundledPacks(AssetBundle bundle) async {
  final manifest = await AssetManifest.loadFromAssetBundle(bundle);
  final paths = <String, List<String>>{};
  for (final asset in manifest.listAssets()) {
    if (!asset.startsWith(_root)) continue;
    final path = asset.substring(_root.length);
    final slash = path.indexOf('/');
    if (slash < 0) continue;
    (paths[path.substring(0, slash)] ??= []).add(path.substring(slash + 1));
  }
  return {
    for (final MapEntry(key: id, value: names) in paths.entries)
      id: await _load(bundle, id, names),
  };
}

/// Flutter gives no size before an asset is loaded, so the count is checked
/// first and the total after each file.
Future<StoryPack?> _load(
  AssetBundle bundle,
  String id,
  List<String> names,
) async {
  if (names.length > Limits.packFiles) return null;
  final files = <String, Uint8List>{};
  var total = 0;
  for (final name in names) {
    final ByteData data;
    try {
      data = await bundle.load('$_root$id/$name');
    } catch (_) {
      return null;
    }
    total += data.lengthInBytes;
    if (total > Limits.packTotalBytes) return null;
    files[name] = Uint8List.sublistView(data);
  }
  // Off the UI thread: checking a long story takes a while on a slow phone.
  final pack = await compute(_tryLoad, files);
  return pack?.manifest.packId == id ? pack : null;
}

StoryPack? _tryLoad(Map<String, Uint8List> files) {
  try {
    return loadPack(files);
  } on PackFormatException {
    return null;
  }
}
