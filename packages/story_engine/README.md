# story_engine

Pure Dart story engine and pack validator. No Flutter and no `dart:io` in `lib/`.

```sh
dart run story_engine:validate path/to/pack        # add --fa for Persian help
```

`map` draws the routes as a Mermaid flowchart. The file is a spoiler, so `.mmd` files are not accepted in this repository:

```sh
dart run story_engine:map path/to/pack story.mmd
```

Contract: [`docs/data-contract.md`](../../docs/data-contract.md).
