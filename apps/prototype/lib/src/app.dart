import 'package:material_ui/material_ui.dart';
import 'package:story_engine/story_engine.dart';
import 'package:story_player/story_player.dart';

const _skins = <StorySkin>[NightCorridorSkin(), PaperNotebookSkin()];

class PrototypeApp extends StatefulWidget {
  const PrototypeApp({super.key, required this.loadPacks, required this.store});

  /// Pack folder name to pack, or to null when the pack failed its checks.
  final Future<Map<String, StoryPack?>> Function() loadPacks;
  final SaveStore store;

  @override
  State<PrototypeApp> createState() => _PrototypeAppState();
}

class _PrototypeAppState extends State<PrototypeApp> {
  late final _packs = widget.loadPacks();
  int _skin = 0;
  bool _playing = false;
  Future<void>? _closing;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'پشت در – نمونه',
    theme: _skins[_skin].theme,
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(
      body: SafeArea(
        child: FutureBuilder(
          future: _packs,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('داستان‌ها باز نشدند.'));
            }
            if (!snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'در حال آماده‌سازی داستان‌ها',
                ),
              );
            }
            return _home(context, snapshot.data!);
          },
        ),
      ),
    ),
  );

  Widget _home(BuildContext context, Map<String, StoryPack?> packs) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Semantics(
        header: true,
        child: const Text(
          'پشت در',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
      ),
      const SizedBox(height: 4),
      const Text('داستان‌های این نسخه آزمایشی و ساختگی‌اند.'),
      const SizedBox(height: 20),
      for (final MapEntry(key: id, value: pack) in packs.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: pack == null
              ? Text('بستهٔ $id سالم نیست و باز نمی‌شود.')
              : FilledButton(
                  onPressed: () => _open(context, pack),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      pack.manifest.title,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
        ),
      if (packs.isEmpty) const Text('هیچ داستانی در برنامه نیست.'),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: () => setState(() => _skin = (_skin + 1) % _skins.length),
        child: Text('ظاهر: ${_skins[_skin].name}'),
      ),
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showLicensePage(context: context),
          child: const Text('مجوزها'),
        ),
      ),
    ],
  );

  /// One story at a time: a second tap while one is opening or open does
  /// nothing. After Back, opening waits until the last step is on disk.
  Future<void> _open(BuildContext context, StoryPack pack) async {
    if (_playing) return;
    _playing = true;
    final navigator = Navigator.of(context);
    StoryController? game;
    try {
      await _closing;
      final opened = game = await StoryController.open(
        pack: pack,
        store: widget.store,
      );
      if (!mounted) return;
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              StoryPlayerScreen(controller: opened, skin: _skins[_skin]),
        ),
      );
    } finally {
      _closing = game?.close();
      _playing = false;
    }
  }
}
