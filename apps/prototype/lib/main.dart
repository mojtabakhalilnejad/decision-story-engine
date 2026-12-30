import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:story_player/story_player.dart';

import 'src/app.dart';

const _channel = MethodChannel('dse/files');

/// The app's private files directory, from `MainActivity`.
Future<Directory> androidFilesDir() async =>
    Directory((await _channel.invokeMethod<String>('filesDir'))!);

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
