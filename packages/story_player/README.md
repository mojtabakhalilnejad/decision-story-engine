# story_player

Flutter player for any `story_engine` pack. It reads only `PlayerView`, so it cannot show a hidden truth.

```dart
registerStoryPlayerLicenses();
final game = await StoryController.open(pack: pack, store: store);
StoryPlayerScreen(controller: game, skin: const NightCorridorSkin());
```

- **Skin:** extend `StorySkin`; change its colors, or override `buildDialogue` and `buildChoice`. Semantics and tap targets stay outside the skin.
- **Saves:** implement `SaveStore`. The controller saves after every step.
- **Font:** Vazirmatn, SIL Open Font License 1.1, in `assets/fonts/OFL.txt`.
