import 'dart:math';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:story_player/story_player.dart';

import 'fixture.dart';

const _skins = <StorySkin>[NightCorridorSkin(), PaperNotebookSkin()];
const _ask = 'از سارا بیشتر می‌پرسم و به حرفش با دقت گوش می‌دهم';

Future<void> _toChoices(WidgetTester tester) =>
    tapOn(tester, find.text('ادامه'));

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  setUpAll(loadFonts);

  group('layout', () {
    const cases = [
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.3),
      (Size(320, 568), 2.0),
      (Size(320, 480), 2.0),
      (Size(568, 320), 1.3),
      (Size(568, 320), 2.0),
    ];
    for (final skin in _skins) {
      for (final (size, scale) in cases) {
        testWidgets('${skin.runtimeType} $size at $scale plays to an ending', (
          tester,
        ) async {
          final game = await openGame();
          await pumpGame(
            tester,
            game,
            skin: skin,
            size: size,
            textScale: scale,
          );
          // An overflow anywhere fails the test by itself.
          await _toChoices(tester);
          await tapOn(tester, find.byTooltip('دفترچهٔ سرنخ‌ها'));
          await tapOn(tester, find.byTooltip('بستن'));
          await tapOn(tester, find.byTooltip('وضعیت و رابطه‌ها'));
          await tapOn(tester, find.byTooltip('بستن'));
          await tapOn(tester, find.byTooltip('شروع دوباره'));
          await tapOn(tester, find.text('بازی تازه'));
          await tapOn(tester, find.text('ادامهٔ بازی فعلی'));
          await tapOn(tester, find.text(_ask));
          await tapOn(tester, find.text('ادامه'));
          expect(find.text('پایان: درِ باز'), findsOneWidget);
        });
      }
    }

    testWidgets('is right to left without help from the host app', (
      tester,
    ) async {
      await pumpGame(tester, await openGame());
      final text = find.textContaining('حیاط ساکت');
      expect(Directionality.of(tester.element(text)), TextDirection.rtl);
      expect(
        tester.getCenter(find.byTooltip('شروع دوباره')).dx,
        lessThan(tester.getCenter(find.text('داستان آزمون')).dx),
      );
    });

    testWidgets('the new line is on screen after a long scene', (tester) async {
      await pumpGame(tester, await openGame(), textScale: 2);
      await _toChoices(tester);
      final line = find.textContaining('این توپ از صبح');
      expect(tester.getTopLeft(line).dy, inInclusiveRange(0, 568));
    });
  });

  group('playing', () {
    testWidgets('shows speaker, history and portrait', (tester) async {
      await pumpGame(tester, await openGame());
      expect(find.bySemanticsLabel('چهرهٔ سارا'), findsNothing);
      await _toChoices(tester);
      expect(find.text('سارا'), findsOneWidget);
      expect(find.textContaining('حیاط ساکت'), findsOneWidget);
      expect(find.bySemanticsLabel('چهرهٔ سارا'), findsOneWidget);
      expect(find.text('ادامه'), findsNothing);
    });

    testWidgets('a locked choice explains itself and does nothing', (
      tester,
    ) async {
      for (final skin in _skins) {
        final game = await openGame();
        await pumpGame(tester, game, skin: skin);
        await _toChoices(tester);
        expect(find.byIcon(Icons.lock_outline), findsOneWidget);
        expect(find.text('سارا هنوز به شما اعتماد کافی ندارد'), findsOneWidget);
        await tapOn(tester, find.text('از دیوار بالا می‌روم'));
        expect(find.text('از دیوار بالا می‌روم'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('notes and relationships follow the story', (tester) async {
      await pumpGame(tester, await openGame());
      await tapOn(tester, find.byTooltip('دفترچهٔ سرنخ‌ها'));
      expect(find.text('هنوز سرنخی پیدا نکرده‌اید.'), findsOneWidget);
      await tapOn(tester, find.byTooltip('بستن'));
      await _toChoices(tester);
      await tapOn(tester, find.byTooltip('دفترچهٔ سرنخ‌ها'));
      expect(find.text('روی پله گرد گچ بود.'), findsOneWidget);
      await tapOn(tester, find.byTooltip('بستن'));
      await tapOn(tester, find.text(_ask));
      await tapOn(tester, find.byTooltip('وضعیت و رابطه‌ها'));
      expect(find.text('اعتماد سارا: ۳ از ۴'), findsOneWidget);
    });

    testWidgets('a double tap makes one decision', (tester) async {
      final store = MemorySaveStore();
      final game = await openGame(store: store);
      await pumpGame(tester, game, size: const Size(320, 1200));
      await _toChoices(tester);
      final at = tester.getCenter(find.text(_ask));
      await tester.tapAt(at);
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(find.text('به در می‌رسید.'), findsOneWidget);
      expect(store.saves['fixture'], contains('"steps":["ask"]'));
    });

    testWidgets('restart asks first and goes back to the start', (
      tester,
    ) async {
      await pumpGame(tester, await openGame());
      await _toChoices(tester);
      await tapOn(tester, find.text(_ask));
      await tapOn(tester, find.byTooltip('شروع دوباره'));
      await tapOn(tester, find.text('از نو با همین شرایط'));
      await tapOn(tester, find.text('ادامهٔ بازی فعلی'));
      expect(find.text('به در می‌رسید.'), findsOneWidget);
      await tapOn(tester, find.byTooltip('شروع دوباره'));
      await tapOn(tester, find.text('از نو با همین شرایط'));
      await tapOn(tester, find.text('شروع دوباره'));
      expect(find.textContaining('حیاط ساکت'), findsOneWidget);
    });

    testWidgets('an ending offers a new game', (tester) async {
      await pumpGame(tester, await openGame());
      await _toChoices(tester);
      await tapOn(tester, find.text('توپ را رها می‌کنم'));
      expect(find.text('پایان: سکوت'), findsOneWidget);
      expect(find.text('کسی چیزی نفهمید.'), findsOneWidget);
      await tapOn(tester, find.text('بازی تازه'));
      expect(find.textContaining('حیاط ساکت'), findsOneWidget);
    });

    testWidgets('nothing hidden reaches widgets or semantics', (tester) async {
      final semantics = tester.ensureSemantics();
      final seen = StringBuffer();
      void look() {
        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          seen.writeln(text.data);
        }
        seen.writeln(
          tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode
                  ?.toStringDeep() ??
              tester
                  .getSemantics(find.byType(StoryPlayerScreen))
                  .toStringDeep(),
        );
      }

      await pumpGame(tester, await openGame());
      look();
      await _toChoices(tester);
      look();
      await tapOn(tester, find.byTooltip('وضعیت و رابطه‌ها'));
      look();
      await tapOn(tester, find.byTooltip('بستن'));
      await tapOn(tester, find.text(_ask));
      await tapOn(tester, find.text('ادامه'));
      look();
      expect(seen.toString(), contains('درِ باز'));
      for (final word in secretWords) {
        expect(seen.toString(), isNot(contains(word)));
      }
      semantics.dispose();
    });
  });

  group('saving', () {
    testWidgets('continues where the player stopped', (tester) async {
      final store = MemorySaveStore();
      final first = await openGame(store: store);
      first.advance(turn: first.view.turn);
      first.choose(0, turn: first.view.turn);
      await first.flush();
      final game = await openGame(store: store);
      expect(game.notice, isNull);
      await pumpGame(tester, game);
      expect(find.text('به در می‌رسید.'), findsOneWidget);
    });

    testWidgets('a damaged save is explained and can be dismissed', (
      tester,
    ) async {
      final store = MemorySaveStore()..saves['fixture'] = '{broken';
      final game = await openGame(store: store);
      expect(store.saves['fixture'], '{broken', reason: 'kept until a step');
      await pumpGame(tester, game, textScale: 2);
      expect(find.textContaining('خراب است'), findsOneWidget);
      expect(find.textContaining('حیاط ساکت'), findsOneWidget);
      await tapOn(tester, find.byTooltip('بستن پیام'));
      expect(find.textContaining('خراب است'), findsNothing);
    });

    test('a save from another version of the story is refused', () async {
      final store = MemorySaveStore();
      final old = await openGame(store: store);
      old.advance(turn: old.view.turn);
      await old.flush();
      final game = await openGame(
        store: store,
        pack: fixturePack(storySha256: 'two'),
      );
      expect(game.notice, contains('تغییر کرده'));
    });

    testWidgets('a failing disk does not stop the game', (tester) async {
      final game = await openGame(store: BrokenStore());
      expect(game.notice, contains('خوانده نشد'));
      await pumpGame(tester, game);
      await _toChoices(tester);
      expect(find.textContaining('بازی ذخیره نشد'), findsOneWidget);
      await tapOn(tester, find.text(_ask));
      expect(find.text('به در می‌رسید.'), findsOneWidget);
    });
  });

  group('chapters', () {
    Color backdrop(WidgetTester tester) =>
        Theme.of(tester.element(find.text('ادامه').hitTestable()))
            .scaffoldBackgroundColor;

    testWidgets('open with their title and color the screen', (tester) async {
      await pumpGame(tester, await openGame(pack: chapterPack()));
      expect(find.text('فصل ۱: باران'), findsOneWidget);
      expect(backdrop(tester), const Color(0xFF0B1014));
      await tapOn(tester, find.text('ادامه'));
      expect(find.text('فصل ۱: باران'), findsNothing);
      await tapOn(tester, find.text('ادامه'));
      await tapOn(tester, find.text('ادامه'));
      expect(find.text('فصل ۲: صبح'), findsOneWidget);
      // No look of its own, so the skin's colors are back.
      expect(
        Theme.of(tester.element(find.text('فصل ۲: صبح')))
            .scaffoldBackgroundColor,
        const NightCorridorSkin().background,
      );
    });

    testWidgets('the notebook has sections, sources, times and news', (
      tester,
    ) async {
      await pumpGame(tester, await openGame(pack: chapterPack()));
      Badge badge() => tester.widget<Badge>(find.byType(Badge));
      expect(badge().isLabelVisible, isFalse);
      await tapOn(tester, find.text('ادامه'));
      await tapOn(tester, find.text('ادامه'));
      expect(badge().isLabelVisible, isTrue);
      await tapOn(tester, find.byTooltip('دفترچهٔ سرنخ‌ها'));
      expect(find.text('آن شب'), findsOneWidget);
      expect(find.text('دیگر سرنخ‌ها'), findsOneWidget);
      expect(find.text('تازه، به گفتهٔ سارا، سه‌شنبه، ۲۱:۴۰'), findsOneWidget);
      await tapOn(tester, find.byTooltip('بستن'));
      await tapOn(tester, find.text('ادامه'));
      expect(badge().isLabelVisible, isFalse);
      await tapOn(tester, find.byTooltip('خط زمانی'));
      expect(find.text('سه‌شنبه، ۲۱:۴۰'), findsOneWidget);
      expect(find.text('به گفتهٔ سارا'), findsOneWidget);
      expect(find.text('رد کفش روی گل بود.'), findsNothing);
    });

    testWidgets('the player can go back to one, after confirming', (
      tester,
    ) async {
      final store = MemorySaveStore();
      final game = await openGame(pack: chapterPack(), store: store);
      await pumpGame(tester, game);
      for (var i = 0; i < 3; i++) {
        await tapOn(tester, find.text('ادامه'));
      }
      await tapOn(tester, find.text('می‌روم'));
      await tapOn(tester, find.text('بازگشت به آغاز یک فصل'));
      final row = find.textContaining('شرایط پنهان داستان');
      expect(
        DefaultTextStyle.of(tester.element(row)).style.fontFamily,
        const NightCorridorSkin().fontFamily,
      );
      await tapOn(tester, find.text('فصل ۲: صبح'));
      await tapOn(tester, find.text('ادامهٔ بازی فعلی'));
      expect(find.text('پایان: درِ باز'), findsOneWidget);

      await tapOn(tester, find.byTooltip('شروع دوباره'));
      await tapOn(tester, find.text('بازگشت به آغاز یک فصل').last);
      await tapOn(tester, find.text('فصل ۲: صبح'));
      await tapOn(tester, find.text('بازگشت به این فصل'));
      expect(find.text('می‌مانم'), findsOneWidget);
      await game.flush();
      final again = await openGame(pack: chapterPack(), store: store);
      expect(again.view.choices, hasLength(2));
      expect(again.view.chapters, hasLength(2));
    });

    testWidgets('a story without them shows none of it', (tester) async {
      await pumpGame(tester, await openGame());
      expect(find.textContaining('فصل'), findsNothing);
      expect(find.byTooltip('خط زمانی'), findsNothing);
      await tapOn(tester, find.byTooltip('شروع دوباره'));
      expect(find.text('بازگشت به آغاز یک فصل'), findsNothing);
    });

    for (final skin in _skins) {
      testWidgets('${skin.runtimeType} fits a small screen in large text', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pumpGame(
          tester,
          await openGame(pack: chapterPack()),
          skin: skin,
          textScale: 2,
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tapOn(tester, find.text('ادامه'));
        await tapOn(tester, find.byTooltip('خط زمانی'));
        await tapOn(tester, find.byTooltip('بستن'));
        await tapOn(tester, find.byTooltip('دفترچهٔ سرنخ‌ها'));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await tapOn(tester, find.byTooltip('بستن'));
        await tapOn(tester, find.byTooltip('شروع دوباره'));
        await tapOn(tester, find.text('بازگشت به آغاز یک فصل'));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        semantics.dispose();
      });
    }
  });

  group('fast taps', () {
    testWidgets('two taps on one choice do not decide the next scene', (
      tester,
    ) async {
      final store = SlowStore();
      final game = await openGame(store: store, pack: twoQuickScenes());
      await pumpGame(tester, game);
      final choice = tester.getCenter(find.text('می‌روم'));
      // No frame in between: the second tap hits the first scene's button.
      await tester.tapAt(choice);
      await tester.tapAt(choice);
      await tester.pumpAndSettle();
      expect(find.text('صحنهٔ دو 1'), findsOneWidget);

      // With a frame in between it is a real tap on the new scene.
      await tapOn(tester, find.text('می‌روم'));
      expect(find.text('پایان: درِ باز'), findsOneWidget);
      store.release();
      await tester.pump();
      store.release();
      await game.flush();
    });

    testWidgets('two taps on continue show the next line only', (tester) async {
      await pumpGame(tester, await openGame(pack: twoQuickScenes(lines: 3)));
      final next = tester.getCenter(find.text('ادامه'));
      await tester.tapAt(next);
      await tester.tapAt(next);
      await tester.pumpAndSettle();
      expect(find.text('صحنهٔ یک 2'), findsOneWidget);
      expect(find.text('صحنهٔ یک 3'), findsNothing);
    });

    testWidgets('two taps on new game start one game', (tester) async {
      var seeds = 0;
      final game = await StoryController.open(
        pack: fixturePack(),
        store: MemorySaveStore(),
        newSeed: () => ++seeds,
      );
      await pumpGame(tester, game);
      await _toChoices(tester);
      await tapOn(tester, find.text('توپ را رها می‌کنم'));
      await tester.ensureVisible(find.text('بازی تازه'));
      await tester.pumpAndSettle();
      final turn = game.view.turn;
      final again = tester.getCenter(find.text('بازی تازه'));
      await tester.tapAt(again);
      await tester.tapAt(again);
      await tester.pumpAndSettle();
      expect(game.view.turn, turn + 1);
      expect(find.textContaining('حیاط ساکت'), findsOneWidget);
    });

    test('a closed game takes no input and writes nothing more', () async {
      final store = SlowStore();
      final game = await openGame(store: store);
      game.advance(turn: game.view.turn);
      final closing = game.close();
      final turn = game.view.turn;
      game
        ..advance(turn: turn)
        ..choose(0, turn: turn)
        ..restart(turn: turn, sameSeed: true);
      expect(game.view.turn, turn);
      var closed = false;
      closing.whenComplete(() => closed = true).ignore();
      await Future<void>.delayed(Duration.zero);
      expect(closed, isFalse, reason: 'the save is not on disk yet');
      store.release();
      await closing;
      expect(store.disk.saves, hasLength(1));
    });
  });

  group('accessibility', () {
    for (final skin in _skins) {
      testWidgets('${skin.runtimeType} meets the guidelines', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpGame(tester, await openGame(), skin: skin);
        Future<void> check() async {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }

        await check();
        await _toChoices(tester);
        await check();
        await tapOn(tester, find.text('توپ را رها می‌کنم'));
        await check();
        semantics.dispose();
      });

      test('${skin.runtimeType} colors keep 4.5:1', () {
        for (final under in [skin.surface, skin.background]) {
          for (final text in [skin.onSurface, skin.muted, skin.accent]) {
            expect(_contrast(text, under), greaterThanOrEqualTo(4.5));
          }
          expect(_contrast(skin.outline, under), greaterThanOrEqualTo(3));
        }
        expect(
          _contrast(skin.onAccent, skin.accent),
          greaterThanOrEqualTo(4.5),
        );
      });
    }

    testWidgets('lines are announced and choices are described', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpGame(tester, await openGame());
      final first = tester.getSemantics(
        find.bySemanticsLabel(RegExp('حیاط ساکت')),
      );
      expect(first.flagsCollection.isLiveRegion, isTrue);
      await _toChoices(tester);
      final second = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^سارا: ')),
      );
      expect(second.flagsCollection.isLiveRegion, isTrue);
      expect(second.id, first.id, reason: 'TalkBack announces a changed node');
      expect(find.bySemanticsLabel('حیاط خالی'), findsOneWidget);

      final open = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^گزینهٔ ۱ از ۳')),
      );
      expect(open.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      final locked = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^گزینهٔ ۲ از ۳')),
      );
      expect(locked.label, contains('قفل است: سارا هنوز'));
      expect(locked.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);

      tester.semantics.tap(find.semantics.byLabel(RegExp('^گزینهٔ ۱ از ۳')));
      await tester.pumpAndSettle();
      expect(find.text('به در می‌رسید.'), findsOneWidget);
      semantics.dispose();
    });
  });
}
