import 'dart:convert';

import 'condition_text.dart';
import 'model.dart';
import 'pack.dart';

/// One self-contained HTML page showing every scene for the story's author.
///
/// It states conditions on truths in full, so it is a spoiler. The page has no
/// script and its policy blocks every network request. All pack text is
/// escaped.
String storyPreview(StoryPack pack) => _Preview(pack).build();

final class _Preview {
  _Preview(this.pack);

  final StoryPack pack;
  final _out = StringBuffer();

  StoryDef get _story => pack.story;

  static String _esc(String text) => const HtmlEscape().convert(text);

  /// Ids and conditions are Latin, so they are isolated inside the RTL page.
  static String _code(String text) => '<code dir="ltr">${_esc(text)}</code>';

  static String _when(Condition? condition) => condition == null
      ? ''
      : ' <span class="when">اگر ${_code(describeCondition(condition, spoilers: true))}</span>';

  String _image(String id, String cssClass) {
    final entry = pack.manifest.media[id]!;
    final type = entry.path.endsWith('.png') ? 'png' : 'webp';
    return '<img class="$cssClass" alt="${_esc(entry.alt)}" '
        'src="data:image/$type;base64,${base64Encode(pack.mediaBytes[id]!)}">';
  }

  String build() {
    final title = _esc(pack.manifest.title);
    _out.write(
      '<!DOCTYPE html>\n<html lang="fa" dir="rtl"><head><meta charset="utf-8">\n'
      '<meta http-equiv="Content-Security-Policy" '
      'content="default-src \'none\'; img-src data:; style-src \'unsafe-inline\'">\n'
      '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
      '<title>پیش‌نمایش $title</title>\n<style>$_css</style></head><body>\n'
      '<header><h1>$title</h1>\n'
      '<p class="warn">این صفحه پاسخ داستان را نشان می‌دهد. آن را منتشر نکنید.</p>\n'
      '<p>شروع: ${_link(_story.start)}</p></header>\n',
    );
    _facts();
    _out.write('<h2>صحنه‌ها</h2>\n<main>\n');
    if (_story.chapters.isEmpty) _story.scenes.values.forEach(_scene);
    for (final chapter in _story.chapters.values) {
      _out.write(
        '<h2 class="chapter">${_esc(chapter.title)} ${_code(chapter.id)}</h2>\n',
      );
      _story.scenes.values
          .where((s) => s.chapter == chapter.id)
          .forEach(_scene);
    }
    _out.write('</main>\n<h2>پایان‌ها</h2>\n');
    for (final ending in _story.endings.values) {
      _out.write(
        '<section class="ending" id="e-${ending.id}"><h3>${_esc(ending.title)} '
        '${_code(ending.id)}</h3><p>${_esc(ending.text)}</p></section>\n',
      );
    }
    _out.write('</body></html>\n');
    return _out.toString();
  }

  void _facts() {
    void list(String title, Iterable<String> rows) {
      if (rows.isEmpty) return;
      _out.write('<details><summary>$title</summary><ul>');
      for (final row in rows) {
        _out.write('<li>$row</li>');
      }
      _out.write('</ul></details>\n');
    }

    list('حقیقت‌های پنهان', [
      for (final truth in _story.truths.values)
        '${_code(truth.id)}: '
            '${_code(truth.draw.map((o) => '${o.value}×${o.weight}').join(', '))}',
    ]);
    list('سرنخ‌ها', [
      for (final clue in _story.clues.values)
        '${_code(clue.id)} دربارهٔ ${_code(clue.about)}: ${_esc(clue.note)}'
            '${clue.source == null ? '' : '، به گفتهٔ ${_esc(_story.characters[clue.source]!.name)}'}'
            '${clue.time == null ? '' : '، ${_esc(clue.time!.label)}'}',
    ]);
    list('متغیرها', [
      for (final v in _story.variables.values)
        '${_code('${v.id} = ${v.initial}')} '
            '${v.playerVisible ? _esc(v.label!) : 'پنهان از بازیکن'}',
    ]);
  }

  void _scene(SceneDef scene) {
    _out.write(
      '<section class="scene" id="s-${scene.id}">'
      '<h3>${_code(scene.id)}</h3>\n${_image(scene.background, 'bg')}\n',
    );
    _effects(scene.onEnter);
    for (final line in scene.lines) {
      final speaker = _story.characters[line.speaker];
      final portrait = speaker?.portraits[line.mood];
      _out.write(
        '<div class="line">'
        '${portrait == null ? '' : _image(portrait, 'portrait')}<p>'
        '${speaker == null ? '' : '<b>${_esc(speaker.name)}:</b> '}'
        '${_esc(line.text)}${_when(line.when)}'
        '${line.reveal == null ? '' : ' <span class="clue">سرنخ ${_code(line.reveal!)}</span>'}'
        '</p></div>\n',
      );
    }
    switch (scene.exit) {
      case ChoiceExit(:final choices):
        _out.write('<ol>');
        for (final choice in choices) {
          _out.write('<li>${_esc(choice.text)}${_when(choice.when)}');
          if (choice.locked != null) {
            _out.write(
              ' <span class="when">وگرنه قفل: ${_esc(choice.locked!)}</span>',
            );
          }
          _effects(choice.effects);
          _routes(choice.next);
          _out.write('</li>');
        }
        _out.write('</ol>');
      case RouteExit(:final next):
        _routes(next);
      case EndingExit(:final ending):
        _out.write(
          '<p>پایان: <a href="#e-$ending">'
          '${_esc(_story.endings[ending]!.title)}</a></p>',
        );
    }
    _out.write('</section>\n');
  }

  void _effects(List<Effect> effects) {
    if (effects.isEmpty) return;
    _out.write(
      '<p class="effects">اثر: ${effects.map((e) => _code(describeEffect(e))).join('، ')}</p>',
    );
  }

  void _routes(List<RouteDef> routes) {
    _out.write('<ul class="routes">');
    for (final route in routes) {
      final otherwise = route.when == null && routes.length > 1
          ? ' <span class="when">در غیر این صورت</span>'
          : '';
      _out.write(
        '<li>برو به ${_link(route.to)}${_when(route.when)}$otherwise</li>',
      );
    }
    _out.write('</ul>');
  }

  String _link(String scene) => '<a href="#s-$scene">${_code(scene)}</a>';

  static const _css = '''
body{margin:0 auto;padding:16px;max-width:1200px;background:#f7f3ea;color:#22262b;font:16px/1.9 Vazirmatn,Tahoma,sans-serif}
h1,h2,h3{line-height:1.5}
a{color:#7c2330}
code{font:14px/1.6 Consolas,Menlo,monospace;background:#e8e0d0;padding:1px 5px;border-radius:4px;display:inline-block;max-width:100%;box-sizing:border-box;overflow-wrap:anywhere}
main>.chapter{grid-column:1/-1;margin:16px 0 0}
main{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,340px),1fr));gap:16px;align-items:start}
.scene,.ending{border:1px solid #8a8171;border-radius:8px;padding:12px;background:#fffdf8}
.ending{margin-bottom:12px}
.scene:target,.ending:target{outline:3px solid #7c2330}
.scene h3,.ending h3{margin:0 0 8px}
.bg{display:block;width:100%;aspect-ratio:2;object-fit:cover;border-radius:6px}
.line{display:flex;gap:8px;align-items:center;border-bottom:1px dashed #c9bfa9}
.line p{margin:8px 0;min-width:0}
.portrait{width:48px;height:60px;object-fit:contain;flex:none}
.when,.clue,.effects{font-size:14px;color:#4d5259}
.warn{border:2px solid #7c2330;padding:8px;border-radius:6px;font-weight:bold}
ol,ul{padding-inline-start:24px;margin:4px 0}
ol{list-style:persian}
ol>li{margin-bottom:12px}
.effects{margin:4px 0}
''';
}
