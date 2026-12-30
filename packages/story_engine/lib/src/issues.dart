enum Severity { error, warning }

/// One validator finding. [code] is stable; [path] points into the pack.
///
/// Messages name ids and locations but never the value of a truth, so that a
/// CI log does not give a solution away.
final class Issue {
  const Issue(
    this.code,
    this.path,
    this.message, {
    this.severity = Severity.error,
  });

  final String code;
  final String path;
  final String message;
  final Severity severity;

  bool get isError => severity == Severity.error;

  @override
  String toString() =>
      '${severity.name.toUpperCase()} $code at $path: $message';
}
