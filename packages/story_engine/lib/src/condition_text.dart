import 'model.dart';

const _symbols = {
  CompareOp.eq: '=',
  CompareOp.ne: '≠',
  CompareOp.lt: '<',
  CompareOp.lte: '≤',
  CompareOp.gt: '>',
  CompareOp.gte: '≥',
};

/// Short text of [condition] for an author. Unless [spoilers] is true, a test
/// of a truth reads "hidden".
String describeCondition(Condition condition, {required bool spoilers}) {
  String of(Condition c) => describeCondition(c, spoilers: spoilers);
  return switch (condition) {
    AllOf(:final items) => '(${items.map(of).join(' and ')})',
    AnyOf(:final items) => '(${items.map(of).join(' or ')})',
    Not(:final item) => 'not ${of(item)}',
    VarTest(:final variable, :final op, :final value) =>
      '$variable ${_symbols[op]} $value',
    TruthTest(:final truth, :final op, :final value) =>
      spoilers ? '$truth ${_symbols[op]} $value' : 'hidden',
    ClueTest(:final clue) => 'knows $clue',
  };
}

/// Spells out conditions on truths, so it is for the author only.
String describeEffect(Effect effect) => effect.when == null
    ? _change(effect)
    : '${_change(effect)} if '
          '${describeCondition(effect.when!, spoilers: true)}';

String _change(Effect effect) => switch (effect) {
  SetVar(:final variable, :final value) => '$variable := $value',
  AddVar(:final variable, :final by) =>
    '$variable ${by < 0 ? '−' : '+'} ${by.abs()}',
  RollVar(:final variable, :final outcomes) =>
    '$variable := random(${outcomes.map((o) => '${o.value}×${o.weight}').join(', ')})',
};
