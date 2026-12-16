# aviary_web

The Aviary web app (Flutter web): the package catalog, package pages with the install command, access requests, admin and tokens.

## Build

```sh
fvm flutter build web
```

The server serves the output: start it with `--web-root aviary_web/build/web` (see the [root README](../README.md#run-it-locally)). The app calls the API on its own origin, so `flutter run` alone cannot load data.

## Test

```sh
fvm flutter test
fvm flutter analyze
```

The design source is [`docs/design/`](../docs/design/identity-brief.md).
