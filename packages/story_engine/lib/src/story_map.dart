import 'model.dart';

/// Draws a story's scenes and routes as a Mermaid flowchart for its author.
///
/// It shows every route, so it is a spoiler. Conditions that read a truth are
/// marked "hidden" instead of being written out.
String storyMap(StoryDef story) {
  final out = StringBuffer('flowchart TD\n');
  void edge(String from, RouteDef route, String label) {
    final notes = [
      if (label.isNotEmpty) label,
      if (route.when != null) _describe(route.when!),
    ];
    final text = notes.isEmpty ? '' : '|"${notes.join(' / ')}"|';
    out.writeln('  $from -->$text s_${route.to}');
  }

  out.writeln('  start(["start"]) --> s_${story.start}');
  for (final scene in story.scenes.values) {
    final id = 's_${scene.id}';
    switch (scene.exit) {
      case ChoiceExit(:final choices):
        out.writeln('  $id{"${scene.id}"}');
        for (final choice in choices) {
          final gated = choice.when == null
              ? choice.id
              : '${choice.id} [${_describe(choice.when!)}]';
          for (final route in choice.next) {
            edge(id, route, gated);
          }
        }
      case RouteExit(:final next):
        out.writeln('  $id["${scene.id}"]');
        for (final route in next) {
          edge(id, route, '');
        }
      case EndingExit(:final ending):
        out
          ..writeln('  $id["${scene.id}"]')
          ..writeln('  $id --> e_$ending(["$ending"])');
    }
  }
  return out.toString();
}

const _symbols = {
  CompareOp.eq: '=',
  CompareOp.ne: '≠',
  CompareOp.lt: '<',
  CompareOp.lte: '≤',
  CompareOp.gt: '>',
  CompareOp.gte: '≥',
};

String _describe(Condition condition) => switch (condition) {
  AllOf(:final items) => '(${items.map(_describe).join(' and ')})',
  AnyOf(:final items) => '(${items.map(_describe).join(' or ')})',
  Not(:final item) => 'not ${_describe(item)}',
  VarTest(:final variable, :final op, :final value) =>
    '$variable ${_symbols[op]} $value',
  TruthTest() => 'hidden',
  ClueTest(:final clue) => 'knows $clue',
};
