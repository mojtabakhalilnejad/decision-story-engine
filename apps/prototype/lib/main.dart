import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:story_player/story_player.dart';

import 'src/app.dart';
import 'src/file_save_store.dart';
import 'src/pack_library.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerStoryPlayerLicenses();
  runApp(
    PrototypeApp(
      loadPacks: () => loadBundledPacks(rootBundle),
      store: FileSaveStore(androidFilesDir),
    ),
  );
}
