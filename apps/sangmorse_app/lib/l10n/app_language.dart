import 'package:flutter/material.dart';

/// Languages supported by the Sangmorse interface.
enum AppLanguage {
  /// Vietnamese (default).
  vi('vi'),

  /// English.
  en('en');

  const AppLanguage(this.code);

  /// BCP-47 language code.
  final String code;

  /// Returns the language for a persisted [name], defaulting to Vietnamese.
  static AppLanguage fromName(String? name) {
    return switch (name) {
      'en' => AppLanguage.en,
      _ => AppLanguage.vi,
    };
  }

  /// Locale used by [MaterialApp].
  Locale get locale => Locale(code);
}

/// Holds the interface language for the whole app.
class AppLanguageController extends ChangeNotifier {
  /// Creates a controller.
  AppLanguageController([AppLanguage language = AppLanguage.vi])
    : _language = language;

  AppLanguage _language;

  /// Current language.
  AppLanguage get language => _language;

  /// Selects a language. No-op when unchanged.
  set language(AppLanguage value) {
    if (_language == value) return;
    _language = value;
    notifyListeners();
  }
}

/// Exposes an [AppLanguageController] to descendant widgets.
class AppLanguageScope extends InheritedNotifier<AppLanguageController> {
  /// Creates a scope.
  const AppLanguageScope({
    super.key,
    required AppLanguageController controller,
    required super.child,
  }) : super(notifier: controller);

  /// The nearest controller, or `null` outside a scope.
  static AppLanguageController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AppLanguageScope>()
        ?.notifier;
  }

  /// The nearest controller, throwing when missing.
  static AppLanguageController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(
      controller != null,
      'AppLanguageScope is missing above this context.',
    );
    return controller!;
  }
}

/// Localized text helpers for screens.
extension AppLanguageBuildContext on BuildContext {
  /// Whether the interface is in English.
  bool get isEnglish =>
      AppLanguageScope.maybeOf(this)?.language == AppLanguage.en;

  /// Picks [vi] or [en] for the current interface language.
  String tr(String vi, String en) => isEnglish ? en : vi;
}
