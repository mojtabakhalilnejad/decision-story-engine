final class ExplorationReport {
  const ExplorationReport({required this.states, required this.reachedEndings});

  final int states;

  /// Ending id to the fewest decisions that reach it.
  final Map<String, int> reachedEndings;
}
