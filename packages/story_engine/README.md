# story_engine

Pure Dart story engine and pack validator. No Flutter and no `dart:io` in `lib/`.

```sh
dart run story_engine:validate path/to/pack        # add --fa for Persian help
```

`map` draws the routes as a Mermaid flowchart. The file is a spoiler, so `.mmd` files are not accepted in this repository:

```sh
dart run story_engine:map path/to/pack story.mmd
```

`preview` writes one offline HTML page with every scene, line, choice, condition and ending. It states the hidden truths, so keep it as private as the story; `.html` files are not accepted here either:

```sh
dart run story_engine:preview path/to/pack preview.html
```

`playtest` plays 200 random games and prints how long they take, in all and by chapter, and how often each ending comes up:

```sh
dart run story_engine:playtest path/to/pack
```

Contract: [`docs/data-contract.md`](../../docs/data-contract.md).
