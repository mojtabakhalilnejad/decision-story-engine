import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled font's license to the app's license page.
void registerStoryPlayerLicenses() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(
      'packages/story_player/assets/fonts/OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(const ['Vazirmatn'], text);
  });
}
