/// Hard limits of contract version 1. Raising one is a contract change.
abstract final class Limits {
  static const manifestBytes = 64 * 1024;
  static const storyBytes = 1024 * 1024;
  static const jsonDepth = 16;

  static const mediaFiles = 200;
  static const mediaFileBytes = 300 * 1024;
  static const mediaTotalBytes = 8 * 1024 * 1024;
  static const packFiles = mediaFiles + 2;
  static const packTotalBytes = mediaTotalBytes + storyBytes + manifestBytes;
  static const mediaMaxWidth = 1080;
  static const mediaMaxHeight = 1920;

  static const variables = 64;
  static const truths = 16;
  static const clues = 64;
  static const characters = 32;
  static const scenes = 500;
  static const endings = 32;
  static const linesPerScene = 40;
  static const choicesPerScene = 6;
  static const routesPerExit = 8;
  static const effectsPerList = 8;
  static const outcomesPerDraw = 8;
  static const enumValues = 8;
  static const conditionDepth = 4;
  static const conditionNodes = 16;
  static const intMagnitude = 1000000;

  static const nameChars = 40;
  static const titleChars = 60;
  static const choiceChars = 90;
  static const lineChars = 320;
  static const endingChars = 800;
  static const altChars = 160;

  /// States the path explorer may visit before the pack counts as unverifiable.
  static const exploredStates = 50000;
  static const initialStates = 256;

  static const saveBytes = 1024 * 1024;

  /// Scenes one game may enter after its first, by a decision or without one.
  /// Play stops here, so every save a game writes can be restored.
  static const transitions = 10000;
}
