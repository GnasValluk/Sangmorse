import 'package:flutter/material.dart';

/// Holds the user's theme preference for the whole app.
///
/// The controller lives above [MaterialApp] so every screen can change the
/// theme from its app bar without threading callbacks through the widget tree.
class ThemeModeController extends ChangeNotifier {
  /// Creates a controller, defaulting to the system theme.
  ThemeModeController([ThemeMode mode = ThemeMode.system]) : _mode = mode;

  ThemeMode _mode;

  /// Current preference.
  ThemeMode get mode => _mode;

  /// Selects a preference. No-op when the value did not change.
  set mode(ThemeMode value) {
    if (_mode == value) return;
    _mode = value;
    notifyListeners();
  }

  /// Switches between light and dark based on the currently rendered theme.
  void toggle(Brightness current) {
    mode = current == Brightness.dark ? ThemeMode.light : ThemeMode.dark;
  }
}

/// Exposes a [ThemeModeController] to descendant screens.
class ThemeModeScope extends InheritedNotifier<ThemeModeController> {
  /// Creates a scope.
  const ThemeModeScope({
    super.key,
    required ThemeModeController controller,
    required super.child,
  }) : super(notifier: controller);

  /// The nearest controller, or `null` when the app was not wrapped in a scope.
  static ThemeModeController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ThemeModeScope>()
        ?.notifier;
  }

  /// The nearest controller, throwing when missing.
  static ThemeModeController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'ThemeModeScope is missing above this context.');
    return controller!;
  }
}

/// App-bar button that flips between the white and black themes.
class ThemeToggleButton extends StatelessWidget {
  /// Creates a theme toggle.
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ThemeModeScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final english = Localizations.localeOf(context).languageCode == 'en';
    final tooltip = dark
        ? (english ? 'Light theme' : 'Giao diện sáng')
        : (english ? 'Dark theme' : 'Giao diện tối');
    return IconButton(
      tooltip: tooltip,
      onPressed: () =>
          controller.toggle(dark ? Brightness.dark : Brightness.light),
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
  }
}
