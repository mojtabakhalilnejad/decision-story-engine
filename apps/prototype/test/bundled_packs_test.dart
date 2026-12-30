import 'package:dse_prototype/src/pack_library.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the packs shipped in the app load', () async {
    final library = await loadBundledPacks(rootBundle);
    expect(library.keys, ['sample_package', 'sample_tea']);
    for (final MapEntry(:key, :value) in library.entries) {
      expect(value?.manifest.packId, key);
    }
  });
}
