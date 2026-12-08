# ui_kit

The Sangmorse design system: a quiet radio-console palette shared by the Flutter
app. It has no dependency on the other Sangmorse packages.

## What is in it

- **Design tokens** — `AppColors`, `AppSpacing`, `AppRadii` and the typography
  scale.
- **Themes** — `AppTheme.light()` (warm paper and ink) and `AppTheme.dark()`
  (charcoal and warm grey), plus a `ThemeModeController`/`ThemeModeScope` that
  persists the user's choice.
- **Brand widgets** — `BrandLogo`, metric chips and small polish widgets used
  across screens.
- **Formatting helpers** — consistent WPM and characters-per-minute labels.

## Usage

```dart
import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

MaterialApp(
  theme: AppTheme.light(),
  darkTheme: AppTheme.dark(),
  home: const HomePage(),
);
```

Wrap the app in a `ThemeModeScope` when you want the light/dark toggle to be
remembered between launches.

## Development

```powershell
flutter test
flutter analyze
```

Part of the [Sangmorse](https://github.com/GnasValluk/Sangmorse) workspace.
Licensed under Apache-2.0; see the repository `LICENSE` and `NOTICE` files.
