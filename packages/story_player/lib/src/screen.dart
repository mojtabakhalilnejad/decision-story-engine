import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:story_engine/story_engine.dart';

import 'controller.dart';
import 'skin.dart';

enum _Restart { sameSeed, newGame, chapter }

/// Plays one story. The caller owns and disposes [controller].
class StoryPlayerScreen extends StatefulWidget {
  const StoryPlayerScreen({
    super.key,
    required this.controller,
    required this.skin,
  });

  final StoryController controller;
  final StorySkin skin;

  @override
  State<StoryPlayerScreen> createState() => _StoryPlayerScreenState();
}

class _StoryPlayerScreenState extends State<StoryPlayerScreen> {
  final _currentLine = GlobalKey();

  StoryController get _game => widget.controller;

  /// In the colors the story asks for now; set by every build.
  late StorySkin _skin;

  @override
  void initState() {
    super.initState();
    _game.addListener(_onStep);
    _showCurrentLine();
  }

  @override
  void dispose() {
    _game.removeListener(_onStep);
    super.dispose();
  }

  void _onStep() {
    setState(() {});
    _showCurrentLine();
  }

  void _showCurrentLine() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _currentLine.currentContext;
      if (line != null && line.mounted) Scrollable.ensureVisible(line);
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = _game.view;
    _skin = widget.skin.withLook(view.look);
    return Theme(
      data: _skin.theme,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (context) => Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  _topBar(context, view),
                  Expanded(child: _body(view)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context, PlayerView view) => Row(
    children: [
      if (Navigator.canPop(context))
        IconButton(
          tooltip: 'بازگشت',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.maybePop(context),
        )
      else
        const SizedBox(width: 12),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            _game.pack.manifest.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _skin.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: 'دفترچهٔ سرنخ‌ها',
        icon: Badge(
          isLabelVisible: view.notes.any((n) => n.isNew),
          backgroundColor: _skin.accent,
          child: const Icon(Icons.menu_book_outlined),
        ),
        onPressed: () => _showNotes(context),
      ),
      if (_hasTimeline)
        IconButton(
          tooltip: 'خط زمانی',
          icon: const Icon(Icons.schedule),
          onPressed: () => _showTimeline(context),
        ),
      IconButton(
        tooltip: 'وضعیت و رابطه‌ها',
        icon: const Icon(Icons.people_outline),
        onPressed: () => _showStatus(context),
      ),
      PopupMenuButton<_Restart>(
        tooltip: 'شروع دوباره',
        icon: const Icon(Icons.replay),
        onSelected: (chosen) => switch (chosen) {
          _Restart.chapter => _showChapters(context),
          _ => _confirmRestart(context, chosen == _Restart.sameSeed),
        },
        itemBuilder: (_) => [
          if (view.chapters.isNotEmpty)
            const PopupMenuItem(
              value: _Restart.chapter,
              child: Text('بازگشت به آغاز یک فصل'),
            ),
          const PopupMenuItem(
            value: _Restart.sameSeed,
            child: Text('از نو با همین شرایط'),
          ),
          const PopupMenuItem(
            value: _Restart.newGame,
            child: Text('بازی تازه'),
          ),
        ],
      ),
    ],
  );

  Widget _body(PlayerView view) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth > box.maxHeight && box.maxWidth >= 480;
      if (wide) {
        return Row(
          children: [
            SizedBox(
              width: box.maxWidth * 0.4,
              height: box.maxHeight,
              child: _picture(view),
            ),
            Expanded(child: _panel(view)),
          ],
        );
      }
      // Larger text needs the room more than the picture does.
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final height = box.maxHeight * 0.42 / max(1, scale);
      return Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: height,
            child: _picture(view),
          ),
          Expanded(child: _panel(view)),
        ],
      );
    },
  );

  Widget _picture(PlayerView view) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        _media(view.backgroundId, BoxFit.cover),
        if (view.line.portraitId case final id?)
          Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: 0.9,
              child: _media(id, BoxFit.contain),
            ),
          ),
        if (view.look case LookView(:final vignette) when vignette > 0)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1,
                stops: const [0.35, 1],
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: vignette / 100),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _media(String id, BoxFit fit) {
    final entry = _game.pack.manifest.media[id]!;
    return LayoutBuilder(
      builder: (context, box) {
        // Decode no more pixels than the box can show: phones with 2 GB of
        // memory should not hold full-size bitmaps.
        final ratio = MediaQuery.devicePixelRatioOf(context);
        final cover = max(
          box.maxWidth,
          box.maxHeight * entry.width / entry.height,
        );
        return Image.memory(
          _game.pack.mediaBytes[id]!,
          fit: fit,
          cacheWidth: (cover * ratio).ceil().clamp(1, entry.width),
          gaplessPlayback: true,
          semanticLabel: entry.alt,
          errorBuilder: (_, _, _) => Center(
            child: Text(
              entry.alt,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _skin.muted),
            ),
          ),
        );
      },
    );
  }

  Widget _panel(PlayerView view) => Column(
    children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_game.notice case final notice?) _notice(notice),
              if (view.opensChapter) _chapterTitle(view.chapters.last),
              for (final line in view.history) _pastLine(line),
              _line(view.line),
              if (_game.isFull && view.ending == null) _tooLong(),
              if (view.choices.isNotEmpty) ..._choices(view),
              if (view.ending case final ending?) ..._ending(ending, view.turn),
            ],
          ),
        ),
      ),
      if (view.canAdvance)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => _game.advance(turn: view.turn),
              child: const Text('ادامه', style: TextStyle(fontSize: 16)),
            ),
          ),
        ),
    ],
  );

  Widget _notice(String text) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsetsDirectional.only(start: 12),
    decoration: BoxDecoration(
      color: _skin.surface,
      border: Border.all(color: _skin.outline),
    ),
    child: Row(
      children: [
        Icon(Icons.info_outline, color: _skin.onSurface),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(text, style: TextStyle(color: _skin.onSurface)),
            ),
          ),
        ),
        IconButton(
          tooltip: 'بستن پیام',
          icon: const Icon(Icons.close),
          onPressed: _game.dismissNotice,
        ),
      ],
    ),
  );

  static String _chapterName(ChapterView chapter) =>
      'فصل ${persianDigits(chapter.number)}: ${chapter.title}';

  Widget _chapterTitle(ChapterView chapter) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: _heading(_chapterName(chapter), size: 20),
  );

  Widget _heading(String text, {double size = 16}) => Semantics(
    header: true,
    child: Text(
      text,
      style: TextStyle(
        color: _skin.accent,
        fontSize: size,
        height: 1.6,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  static String _spoken(LineView line) => line.speakerName == null
      ? line.text
      : '${line.speakerName}: ${line.text}';

  Widget _pastLine(LineView line) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      _spoken(line),
      style: TextStyle(color: _skin.muted, fontSize: 14, height: 1.6),
    ),
  );

  Widget _line(LineView line) => Semantics(
    key: _currentLine,
    container: true,
    liveRegion: true,
    label: _spoken(line),
    child: ExcludeSemantics(child: _skin.buildDialogue(context, line)),
  );

  Widget _tooLong() => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Text(
      'این بازی خیلی طولانی شده است. برای ادامه از نو شروع کنید.',
      style: TextStyle(color: _skin.onSurface, fontSize: 15),
    ),
  );

  List<Widget> _choices(PlayerView view) => [
    Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Semantics(
        header: true,
        child: Text(
          'چه می‌کنید؟',
          style: TextStyle(
            color: _skin.onSurface,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
    for (final choice in view.choices)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _choice(choice, view),
      ),
  ];

  Widget _choice(ChoiceView choice, PlayerView view) {
    final position =
        'گزینهٔ ${persianDigits(choice.index + 1)} از ${persianDigits(view.choices.length)}';
    final locked = choice.enabled ? '' : '. قفل است: ${choice.lockedReason}';
    final onTap = choice.enabled
        ? () => _game.choose(choice.index, turn: view.turn)
        : null;
    return Semantics(
      container: true,
      button: true,
      enabled: choice.enabled,
      label: '$position. ${choice.text}$locked',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_skin.radius),
        child: _skin.buildChoice(context, choice),
      ),
    );
  }

  List<Widget> _ending(EndingView ending, int turn) => [
    const SizedBox(height: 16),
    Semantics(
      header: true,
      child: Text(
        'پایان: ${ending.title}',
        style: TextStyle(
          color: _skin.accent,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    const SizedBox(height: 8),
    Text(
      ending.text,
      style: TextStyle(color: _skin.onSurface, fontSize: 16, height: 1.8),
    ),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: () => _game.restart(turn: turn, sameSeed: false),
      child: const Text('بازی تازه'),
    ),
    const SizedBox(height: 8),
    OutlinedButton(
      onPressed: () => _game.restart(turn: turn, sameSeed: true),
      child: const Text('از نو با همین شرایط'),
    ),
    if (_game.view.chapters.length > 1) ...[
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => _showChapters(context),
        child: const Text('بازگشت به آغاز یک فصل'),
      ),
    ],
  ];

  void _showNotes(BuildContext context) {
    final notes = _game.view.notes;
    _sheet(context, 'سرنخ‌ها', [
      for (final (i, note) in notes.indexed) ...[
        if (i == 0 ? note.topic != null : note.topic != notes[i - 1].topic)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _heading(note.topic ?? 'دیگر سرنخ‌ها'),
          ),
        _note(note, [if (note.isNew) 'تازه', ?_source(note), ?note.timeLabel]),
      ],
      if (notes.isEmpty) _sheetRow('هنوز سرنخی پیدا نکرده‌اید.'),
    ]);
  }

  /// The same for every state of the game, so it gives nothing away.
  late final _hasTimeline = _game.pack.story.clues.values.any(
    (clue) => clue.time != null,
  );

  void _showTimeline(BuildContext context) => _sheet(context, 'خط زمانی', [
    for (final note in _game.view.timeline) ...[
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _heading(note.timeLabel!),
      ),
      _note(note, [?_source(note)]),
    ],
    if (_game.view.timeline.isEmpty) _sheetRow('هنوز زمان چیزی را نمی‌دانید.'),
  ]);

  static String? _source(NoteView note) =>
      note.sourceName == null ? null : 'به گفتهٔ ${note.sourceName}';

  Widget _note(NoteView note, List<String> about) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sheetRow(note.text),
        if (about.isNotEmpty)
          Text(
            about.join('، '),
            style: TextStyle(color: _skin.muted, fontSize: 14, height: 1.6),
          ),
      ],
    ),
  );

  void _showChapters(BuildContext context) {
    final view = _game.view;
    _sheet(context, 'بازگشت به آغاز یک فصل', [
      _sheetRow('شرایط پنهان داستان و تصمیم‌های پیش از آن فصل می‌مانند.'),
      for (final (i, chapter) in view.chapters.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton(
            onPressed: () async {
              Navigator.pop(context);
              if (await _confirm(
                _chapterName(chapter),
                'هر چه از آغاز این فصل به بعد پیش آمده پاک می‌شود.',
                'بازگشت به این فصل',
              )) {
                _game.returnToChapter(i, turn: view.turn);
              }
            },
            child: Text(_chapterName(chapter), textAlign: TextAlign.center),
          ),
        ),
    ]);
  }

  void _showStatus(
    BuildContext context,
  ) => _sheet(context, 'وضعیت و رابطه‌ها', [
    for (final item in _game.view.status)
      _sheetRow(
        '${item.label}${item.characterName == null ? '' : ' ${item.characterName}'}: ${item.value}',
        number: item.number,
        max: item.max,
      ),
    if (_game.view.status.isEmpty)
      _sheetRow('این داستان وضعیتی برای نمایش ندارد.'),
  ]);

  Widget _sheetRow(String text, {int? number, int? max}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: TextStyle(color: _skin.onSurface, fontSize: 16, height: 1.6),
        ),
        if (number != null && max != null && max > 0)
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: number / max,
              minHeight: 6,
              color: _skin.accent,
              backgroundColor: _skin.background,
            ),
          ),
      ],
    ),
  );

  // Routes live above this screen's Theme and Directionality, so both are
  // applied again inside them.
  Widget _inSkin(Widget child) => Theme(
    data: _skin.theme,
    child: Directionality(textDirection: TextDirection.rtl, child: child),
  );

  void _sheet(BuildContext context, String title, List<Widget> rows) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _skin.surface,
      builder: (context) => _inSkin(
        // The sheet's own material may have been given the app's theme.
        Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.8,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: TextStyle(
                                color: _skin.accent,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'بستن',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    ...rows,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRestart(BuildContext context, bool sameSeed) async {
    final turn = _game.view.turn;
    if (await _confirm(
      sameSeed ? 'از نو با همین شرایط' : 'بازی تازه',
      sameSeed
          ? 'بازی فعلی پاک می‌شود و همین داستان با همین شرایط از اول شروع می‌شود.'
          : 'بازی فعلی پاک می‌شود. ممکن است این بار ماجرا فرق داشته باشد.',
      'شروع دوباره',
    )) {
      _game.restart(turn: turn, sameSeed: sameSeed);
    }
  }

  /// False as well when this screen has gone in the meantime.
  Future<bool> _confirm(String title, String text, String action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _inSkin(
        AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('ادامهٔ بازی فعلی'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
    return confirmed == true && mounted;
  }
}
