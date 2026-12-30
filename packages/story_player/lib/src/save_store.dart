/// Keeps one save per pack. Implementations may throw; the player handles it.
abstract interface class SaveStore {
  Future<String?> read(String packId);
  Future<void> write(String packId, String save);
}

/// For tests and for running without a disk.
final class MemorySaveStore implements SaveStore {
  final Map<String, String> saves = {};

  @override
  Future<String?> read(String packId) async => saves[packId];

  @override
  Future<void> write(String packId, String save) async => saves[packId] = save;
}
