/// Small generator (SplitMix32) with a published algorithm, so a saved seed
/// gives the same story on every Dart version. `dart:math` promises no such
/// thing. Not for cryptography.
///
/// The state is one 32-bit integer and the arithmetic needs 64-bit ints, so
/// this file targets native platforms, not the web.
final class SeededRng {
  SeededRng(int seed) : state = seed & _mask;

  static const _mask = 0xFFFFFFFF;

  int state;

  int nextUint32() {
    state = (state + 0x9E3779B9) & _mask;
    var z = state;
    z = ((z ^ (z >> 16)) * 0x21F0AAAD) & _mask;
    z = ((z ^ (z >> 15)) * 0x735A2D97) & _mask;
    return z ^ (z >> 15);
  }

  /// Uniform in `[0, bound)`, without modulo bias.
  int below(int bound) {
    final limit = 0x100000000 - (0x100000000 % bound);
    while (true) {
      final value = nextUint32();
      if (value < limit) return value % bound;
    }
  }
}
