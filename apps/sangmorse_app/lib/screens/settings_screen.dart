import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:url_launcher/url_launcher.dart';

import '../audio/morse_player.dart';
import '../data/custom_symbols.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../data/speed_profile.dart';
import '../l10n/app_language.dart';
import '../widgets/adaptive_slider.dart';
import '../widgets/custom_symbol_dialog.dart';
import '../widgets/speed_calibration_note.dart';
import 'calibration_screen.dart';
import 'message_library_screen.dart';

const String _repositoryUrl = 'https://github.com/GnasValluk/Sangmorse';
const String _releasesUrl =
    'https://github.com/GnasValluk/Sangmorse/releases/latest';

/// Full-page settings tab: language, appearance, profile, audio and library.
class SettingsScreen extends StatefulWidget {
  /// Creates the settings screen.
  const SettingsScreen({
    super.key,
    required this.controller,
    this.player,
    this.onUseMessage,
  });

  /// Local learner profile.
  final ProgressController controller;

  /// Shared audio player used by the embedded audio calibration section.
  final MorsePlayer? player;

  /// Called when a saved transmission should replace the composer text.
  final ValueChanged<String>? onUseMessage;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _name = TextEditingController(
    text: widget.controller.data.settings.displayName,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _update(LearnerSettings settings) {
    return widget.controller.updateSettings(settings);
  }

  void _setLanguage(AppLanguage language) {
    AppLanguageScope.of(context).language = language;
  }

  void _setTheme(ThemeMode mode) {
    ThemeModeScope.of(context).mode = mode;
  }

  Future<void> _saveName() async {
    final settings = widget.controller.data.settings.copyWith(
      displayName: _name.text.trim(),
    );
    await _update(settings);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr(
            'Đã lưu hồ sơ trên thiết bị.',
            'Profile saved on this device.',
          ),
        ),
      ),
    );
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Xóa lịch sử?', 'Clear history?')),
        content: Text(
          context.tr(
            'Các lượt luyện sẽ bị xóa khỏi thiết bị. Thẻ ôn tập, lộ trình Koch '
                'và thư viện bản điện được giữ lại.',
            'Practice attempts will be removed. SRS cards, Koch progress and '
                'the transmission library are kept.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Xóa', 'Clear')),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.controller.clearHistory();
  }

  void _openLibrary() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessageLibraryScreen(
          controller: widget.controller,
          onUse: widget.onUseMessage,
        ),
      ),
    );
  }

  Future<void> _editCustomSymbol({String? symbol}) async {
    final settings = widget.controller.data.settings;
    final saved = await showDialog<CustomSymbolResult>(
      context: context,
      builder: (_) => CustomSymbolDialog(
        symbol: symbol,
        pattern: symbol == null ? null : settings.customSymbols[symbol],
        numeralStyle: settings.numeralStyle,
        customSymbols: settings.customSymbols,
      ),
    );
    if (saved == null || !mounted) return;

    final next = <String, String>{
      ...widget.controller.data.settings.customSymbols,
    };
    if (symbol != null && symbol != saved.symbol) next.remove(symbol);
    next[saved.symbol] = saved.pattern;
    await _update(
      widget.controller.data.settings.copyWith(
        customSymbols: Map.unmodifiable(next),
      ),
    );
  }

  Future<void> _deleteCustomSymbol(String symbol) async {
    final settings = widget.controller.data.settings;
    final next = <String, String>{...settings.customSymbols}..remove(symbol);
    await _update(settings.copyWith(customSymbols: Map.unmodifiable(next)));
  }

  Future<void> _updateSlowSignals({
    bool? enabled,
    Set<String>? symbols,
    double? percent,
  }) {
    final settings = widget.controller.data.settings;
    return _update(
      settings.copyWith(
        slowSignalsEnabled: enabled,
        slowSignalSymbols: symbols,
        slowSignalPercent: percent,
      ),
    );
  }

  Future<void> _addSlowSymbol() async {
    final input = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Thêm ký hiệu', 'Add a symbol')),
        content: TextField(
          key: const Key('slowSymbolInput'),
          controller: input,
          autofocus: true,
          maxLength: 2,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: context.tr('Ký hiệu', 'Symbol'),
            hintText: '= + A 5',
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            key: const Key('slowSymbolConfirm'),
            onPressed: () => Navigator.of(dialogContext).pop(input.text),
            child: Text(context.tr('Thêm', 'Add')),
          ),
        ],
      ),
    );
    input.dispose();
    if (raw == null || !mounted) return;
    final symbol = normalizeCustomSymbol(raw);
    if (symbol == null) return;
    final settings = widget.controller.data.settings;
    await _updateSlowSignals(symbols: {...settings.slowSignalSymbols, symbol});
  }

  Future<void> _removeSlowSymbol(String symbol) {
    final settings = widget.controller.data.settings;
    final next = <String>{...settings.slowSignalSymbols}..remove(symbol);
    return _updateSlowSignals(symbols: next);
  }

  Future<void> _clearCustomSymbols() async {
    final settings = widget.controller.data.settings;
    if (settings.customSymbols.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          context.tr('Xóa ký hiệu tự tạo?', 'Delete custom symbols?'),
        ),
        content: Text(
          context.tr(
            'Mọi thay đổi tín hiệu và ký hiệu mới sẽ trở về bảng ITU chuẩn.',
            'Every custom override and new symbol will return to the standard '
                'ITU table.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            key: const Key('customSymbolsClearConfirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.tr('Xóa', 'Clear')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _update(settings.copyWith(customSymbols: const {}));
    }
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.parse(url);
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Không mở được liên kết. Địa chỉ: $url',
              'Could not open the link. Address: $url',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final language =
        AppLanguageScope.maybeOf(context)?.language ??
        AppLanguage.fromName(widget.controller.data.settings.language);
    final themeMode = ThemeModeScope.maybeOf(context)?.mode ?? ThemeMode.system;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Cài đặt', 'Settings')),
        actions: const [ThemeToggleButton(), SizedBox(width: 8)],
      ),
      body: AmbientBackdrop(
        intensity: 0.5,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final settings = widget.controller.data.settings;
              final compact = MediaQuery.sizeOf(context).width < 700;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  compact ? 10 : 20,
                  8,
                  compact ? 10 : 20,
                  32,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.tr(
                            'Tùy chỉnh trải nghiệm',
                            'Tune your setup',
                          ),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.tr(
                            'Mọi thay đổi được lưu trên thiết bị.',
                            'Every change is saved on this device.',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _SectionCard(
                          icon: Icons.translate,
                          title: context.tr('Ngôn ngữ', 'Language'),
                          child: SegmentedButton<AppLanguage>(
                            key: const Key('languageSegmented'),
                            segments: [
                              ButtonSegment(
                                value: AppLanguage.vi,
                                label: Text(
                                  context.tr('Tiếng Việt', 'Vietnamese'),
                                ),
                              ),
                              ButtonSegment(
                                value: AppLanguage.en,
                                label: Text(context.tr('Tiếng Anh', 'English')),
                              ),
                            ],
                            selected: {language},
                            onSelectionChanged: (value) =>
                                _setLanguage(value.first),
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.palette_outlined,
                          title: context.tr('Giao diện', 'Appearance'),
                          child: SegmentedButton<ThemeMode>(
                            key: const Key('themeSegmented'),
                            segments: [
                              ButtonSegment(
                                value: ThemeMode.system,
                                icon: const Icon(
                                  Icons.brightness_auto_outlined,
                                ),
                                label: Text(context.tr('Tự động', 'Auto')),
                              ),
                              ButtonSegment(
                                value: ThemeMode.light,
                                icon: const Icon(Icons.light_mode_outlined),
                                label: Text(context.tr('Sáng', 'Light')),
                              ),
                              ButtonSegment(
                                value: ThemeMode.dark,
                                icon: const Icon(Icons.dark_mode_outlined),
                                label: Text(context.tr('Tối', 'Dark')),
                              ),
                            ],
                            selected: {themeMode},
                            onSelectionChanged: (value) =>
                                _setTheme(value.first),
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.person_outline,
                          title: context.tr('Hồ sơ', 'Profile'),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final field = TextField(
                                key: const Key('settingsProfileName'),
                                controller: _name,
                                decoration: InputDecoration(
                                  labelText: context.tr(
                                    'Tên hiển thị',
                                    'Display name',
                                  ),
                                  hintText: context.tr(
                                    'Không bắt buộc',
                                    'Optional',
                                  ),
                                  prefixIcon: const Icon(Icons.badge_outlined),
                                ),
                                onSubmitted: (_) => _saveName(),
                              );
                              final save = FilledButton.icon(
                                onPressed: _saveName,
                                icon: const Icon(Icons.save_outlined),
                                label: Text(context.tr('Lưu', 'Save')),
                              );
                              if (constraints.maxWidth < 420) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    field,
                                    const SizedBox(height: 8),
                                    save,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: field),
                                  const SizedBox(width: 10),
                                  save,
                                ],
                              );
                            },
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.speed,
                          title: context.tr('Tốc độ & âm sắc', 'Speed & tone'),
                          child: Builder(
                            builder: (context) {
                              final calibration = calibrationForContent(
                                kind: MessageKind.letters,
                                numeralStyle: settings.numeralStyle,
                                groups: settings.selfTestGroups,
                                groupSize: 5,
                                slowSignals: settings.slowSignalsEnabled
                                    ? settings.slowSignalSymbols
                                    : const {},
                                slowSignalPercent: settings.slowSignalsEnabled
                                    ? settings.slowSignalPercent
                                    : 0,
                              );
                              final speedScale =
                                  settings.speedUnit ==
                                      SpeedUnit.charactersPerMinute
                                  ? calibration.cpmPerWpm
                                  : 1.0;
                              return Column(
                                children: [
                                  AdaptiveSlider(
                                    label: context.tr('Tốc độ', 'Speed'),
                                    value: settings.wpm,
                                    min: 10,
                                    max: 40,
                                    divisions: ((40 - 10) * speedScale).round(),
                                    unit: speedUnitSuffix(
                                      settings.speedUnit,
                                      english: context.isEnglish,
                                    ),
                                    displayScale: speedScale,
                                    sliderKey: const Key('settingsWpm'),
                                    onChanged: (value) => _update(
                                      settings.copyWith(
                                        wpm: value,
                                        farnsworthWpm: settings.farnsworthWpm
                                            .clamp(5.0, value)
                                            .toDouble(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SpeedCalibrationNote(
                                    key: const Key(
                                      'settingsSpeedCalibrationNote',
                                    ),
                                    wpm: settings.wpm,
                                    calibration: calibration,
                                    unit: settings.speedUnit,
                                    contentType: SpeedContentType.letters,
                                    slowSignalsActive:
                                        settings.slowSignalsEnabled &&
                                        settings.slowSignalSymbols.isNotEmpty &&
                                        settings.slowSignalPercent > 0,
                                    farnsworthWpm:
                                        settings.farnsworth &&
                                            settings.farnsworthWpm <
                                                settings.wpm
                                        ? settings.farnsworthWpm
                                        : null,
                                  ),
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: SegmentedButton<SpeedUnit>(
                                      key: const Key('settingsSpeedUnit'),
                                      segments: [
                                        ButtonSegment(
                                          value: SpeedUnit.charactersPerMinute,
                                          label: Text(
                                            context.tr('Chữ/phút', 'Chars/min'),
                                          ),
                                        ),
                                        ButtonSegment(
                                          value: SpeedUnit.wordsPerMinute,
                                          label: const Text('WPM'),
                                        ),
                                      ],
                                      selected: {settings.speedUnit},
                                      onSelectionChanged: (selection) =>
                                          _update(
                                            settings.copyWith(
                                              speedUnit: selection.first,
                                            ),
                                          ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  AdaptiveSlider(
                                    label: context.tr('Âm sắc', 'Tone'),
                                    value: settings.toneHz,
                                    min: 400,
                                    max: 1500,
                                    divisions: 22,
                                    unit: ' Hz',
                                    sliderKey: const Key('settingsTone'),
                                    onChanged: (value) => _update(
                                      settings.copyWith(toneHz: value),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      context.tr(
                                        'Kiểu chỉnh khi phát',
                                        'Live controls',
                                      ),
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: SegmentedButton<LiveControlStyle>(
                                      key: const Key(
                                        'settingsLiveControlStyle',
                                      ),
                                      segments: [
                                        ButtonSegment(
                                          value: LiveControlStyle.stepper,
                                          icon: const Icon(
                                            Icons.exposure_outlined,
                                          ),
                                          label: Text(
                                            context.tr('Nút +/−', 'Buttons'),
                                          ),
                                        ),
                                        ButtonSegment(
                                          value: LiveControlStyle.slider,
                                          icon: const Icon(Icons.tune),
                                          label: Text(
                                            context.tr('Thanh trượt', 'Slider'),
                                          ),
                                        ),
                                      ],
                                      selected: {settings.liveControlStyle},
                                      onSelectionChanged: (selection) =>
                                          _update(
                                            settings.copyWith(
                                              liveControlStyle: selection.first,
                                            ),
                                          ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.tune,
                          title: context.tr(
                            'Khoảng nghỉ & chữ số',
                            'Spacing & digits',
                          ),
                          child: Column(
                            children: [
                              SwitchListTile.adaptive(
                                key: const Key('settingsFarnsworth'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  context.tr(
                                    'Giãn cách Farnsworth',
                                    'Farnsworth spacing',
                                  ),
                                ),
                                subtitle: Text(
                                  context.tr(
                                    'Giữ tốc độ ký tự, nới khoảng nghỉ.',
                                    'Keep character speed, widen spaces.',
                                  ),
                                ),
                                value: settings.farnsworth,
                                onChanged: (value) => _update(
                                  settings.copyWith(farnsworth: value),
                                ),
                              ),
                              if (settings.farnsworth)
                                AdaptiveSlider(
                                  label: context.tr('Hiệu dụng', 'Effective'),
                                  value: settings.farnsworthWpm,
                                  min: 5,
                                  max: settings.wpm,
                                  divisions: settings.wpm > 5
                                      ? ((settings.wpm - 5) *
                                                speedUnitScale(
                                                  settings.speedUnit,
                                                ))
                                            .round()
                                      : 1,
                                  unit: speedUnitSuffix(
                                    settings.speedUnit,
                                    english: context.isEnglish,
                                  ),
                                  displayScale: speedUnitScale(
                                    settings.speedUnit,
                                  ),
                                  onChanged: (value) => _update(
                                    settings.copyWith(farnsworthWpm: value),
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SegmentedButton<NumeralStyle>(
                                  segments: [
                                    ButtonSegment(
                                      value: NumeralStyle.full,
                                      label: Text(
                                        context.tr('Số đầy đủ', 'Full digits'),
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: NumeralStyle.abbreviated,
                                      label: Text(
                                        context.tr('Số tắt', 'Abbreviated'),
                                      ),
                                    ),
                                  ],
                                  selected: {settings.numeralStyle},
                                  onSelectionChanged: (value) => _update(
                                    settings.copyWith(
                                      numeralStyle: value.first,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.slow_motion_video,
                          title: context.tr(
                            'Làm chậm tín hiệu',
                            'Signal slowdown',
                          ),
                          child: Column(
                            children: [
                              SwitchListTile.adaptive(
                                key: const Key('settingsSlowSignals'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  context.tr(
                                    'Bật làm chậm ký hiệu',
                                    'Enable signal slowdown',
                                  ),
                                ),
                                subtitle: Text(
                                  context.tr(
                                    'Kéo dài riêng ký hiệu được chọn. Khoảng '
                                        'nghỉ giữa các ký tự vẫn giữ tốc độ.',
                                    'Stretch only the selected symbols. Gaps '
                                        'between characters keep the same speed.',
                                  ),
                                ),
                                value: settings.slowSignalsEnabled,
                                onChanged: (value) =>
                                    _updateSlowSignals(enabled: value),
                              ),
                              if (settings.slowSignalsEnabled) ...[
                                AdaptiveSlider(
                                  key: const Key('settingsSlowPercent'),
                                  label: context.tr('Mức làm chậm', 'Slowdown'),
                                  value: settings.slowSignalPercent,
                                  min: 0,
                                  max: 80,
                                  divisions: 80,
                                  unit: '%',
                                  onChanged: (value) =>
                                      _updateSlowSignals(percent: value),
                                ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    context.tr(
                                      'Ký hiệu được làm chậm',
                                      'Slowed symbols',
                                    ),
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final symbol
                                          in settings.slowSignalSymbols.toList()
                                            ..sort())
                                        InputChip(
                                          key: Key('slowSymbol_$symbol'),
                                          label: Text(symbol),
                                          onDeleted: () =>
                                              _removeSlowSymbol(symbol),
                                        ),
                                      ActionChip(
                                        key: const Key('settingsAddSlowSymbol'),
                                        avatar: const Icon(Icons.add, size: 16),
                                        label: Text(context.tr('Thêm', 'Add')),
                                        onPressed: _addSlowSymbol,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.keyboard_alt_outlined,
                          title: context.tr('Ký hiệu tự tạo', 'Custom symbols'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                context.tr(
                                  'Thêm ký tự mới hoặc đổi tín hiệu chấm-gạch '
                                      'của ký tự có sẵn. Cảnh báo sẽ hiện khi '
                                      'tín hiệu bị trùng.',
                                  'Add a new character or change the dot-dash '
                                      'signal of an existing one. A warning '
                                      'appears when a signal is duplicated.',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (settings.customSymbols.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    context.tr(
                                      'Chưa có ký hiệu tự tạo. Bảng ITU đang '
                                          'được dùng.',
                                      'No custom symbols yet. The ITU table is '
                                          'in use.',
                                    ),
                                    key: const Key('customSymbolsEmpty'),
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                )
                              else
                                for (final entry
                                    in settings.customSymbols.entries)
                                  ListTile(
                                    key: Key('customSymbol_${entry.key}'),
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      radius: 18,
                                      child: Text(
                                        entry.key,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      '${entry.key}  '
                                      '${entry.value.replaceAll('.', '·').replaceAll('-', '−')}',
                                      style: TextStyle(
                                        fontFamily: AppTheme.monoFamily,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      baseAlphabetFor(
                                                settings.numeralStyle,
                                              ).codeFor(entry.key) ==
                                              null
                                          ? context.tr(
                                              'Ký hiệu mới',
                                              'New symbol',
                                            )
                                          : context.tr(
                                              'Ghi đè tín hiệu chuẩn',
                                              'Overrides the standard signal',
                                            ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: context.tr(
                                            'Sửa ký hiệu',
                                            'Edit symbol',
                                          ),
                                          onPressed: () => _editCustomSymbol(
                                            symbol: entry.key,
                                          ),
                                          icon: const Icon(Icons.edit_outlined),
                                        ),
                                        IconButton(
                                          tooltip: context.tr(
                                            'Xóa ký hiệu',
                                            'Delete symbol',
                                          ),
                                          onPressed: () =>
                                              _deleteCustomSymbol(entry.key),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton.tonalIcon(
                                    key: const Key('settingsAddCustomSymbol'),
                                    onPressed: _editCustomSymbol,
                                    icon: const Icon(Icons.add),
                                    label: Text(
                                      context.tr('Thêm ký hiệu', 'Add symbol'),
                                    ),
                                  ),
                                  if (settings.customSymbols.isNotEmpty)
                                    TextButton.icon(
                                      key: const Key(
                                        'settingsClearCustomSymbols',
                                      ),
                                      onPressed: _clearCustomSymbols,
                                      icon: const Icon(Icons.restart_alt),
                                      label: Text(
                                        context.tr(
                                          'Về bảng chuẩn',
                                          'Reset to standard',
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.visibility_outlined,
                          title: context.tr(
                            'Đáp án bài kiểm tra',
                            'Test answers',
                          ),
                          child: Column(
                            children: [
                              SwitchListTile.adaptive(
                                key: const Key('settingsRevealDuring'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  context.tr(
                                    'Hiện đáp án trong lúc thi',
                                    'Show answers while testing',
                                  ),
                                ),
                                subtitle: Text(
                                  context.tr(
                                    'Chỉ áp dụng cho bài tự kiểm tra. Ca thi '
                                        'giáo viên luôn giữ kín đáp án.',
                                    'Applies to self-tests only. Teacher-hosted '
                                        'exams never reveal answers.',
                                  ),
                                ),
                                value: settings.revealAnswersDuringTest,
                                onChanged: (value) => _update(
                                  settings.copyWith(
                                    revealAnswersDuringTest: value,
                                  ),
                                ),
                              ),
                              SwitchListTile.adaptive(
                                key: const Key('settingsRevealAfter'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  context.tr(
                                    'Hiện đáp án sau khi thi',
                                    'Show answers after a test',
                                  ),
                                ),
                                subtitle: Text(
                                  context.tr(
                                    'Hiện đáp án và đối chiếu từng ký tự khi nộp bài.',
                                    'Show the answer and per-character diff after submitting.',
                                  ),
                                ),
                                value: settings.revealAnswersAfterTest,
                                onChanged: (value) => _update(
                                  settings.copyWith(
                                    revealAnswersAfterTest: value,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.assignment_turned_in_outlined,
                          title: context.tr(
                            'Thẻ tự kiểm tra',
                            'Self-test card',
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr(
                                  'Tự động ẩn phần tự kiểm tra nhanh trên điện '
                                      'thoại và hiện trên màn hình rộng. Chọn '
                                      'Hiện hoặc Ẩn để ghi đè.',
                                  'Auto hides the quick self-test on phones and '
                                      'shows it on wide screens. Choose Show or '
                                      'Hide to override.',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SegmentedButton<QuickSelfTestVisibility>(
                                  key: const Key('settingsQuickSelfTest'),
                                  segments: [
                                    ButtonSegment(
                                      value: QuickSelfTestVisibility.auto,
                                      icon: const Icon(
                                        Icons.brightness_auto_outlined,
                                      ),
                                      label: Text(
                                        context.tr('Tự động', 'Auto'),
                                      ),
                                    ),
                                    ButtonSegment(
                                      value: QuickSelfTestVisibility.show,
                                      icon: const Icon(
                                        Icons.visibility_outlined,
                                      ),
                                      label: Text(context.tr('Hiện', 'Show')),
                                    ),
                                    ButtonSegment(
                                      value: QuickSelfTestVisibility.hide,
                                      icon: const Icon(
                                        Icons.visibility_off_outlined,
                                      ),
                                      label: Text(context.tr('Ẩn', 'Hide')),
                                    ),
                                  ],
                                  selected: {settings.quickSelfTest},
                                  onSelectionChanged: (selection) => _update(
                                    settings.copyWith(
                                      quickSelfTest: selection.first,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.radio,
                          title: context.tr(
                            'Máy thu sóng ngắn',
                            'Shortwave receiver',
                          ),
                          child: Column(
                            children: [
                              SwitchListTile.adaptive(
                                key: const Key('settingsRadioEnabled'),
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  context.tr(
                                    'Bật mô phỏng máy thu',
                                    'Enable receiver simulation',
                                  ),
                                ),
                                subtitle: Text(
                                  settings.radioEnabled
                                      ? context.tr(
                                          'Nhiễu ${(settings.radioNoise * 100).round()}% · '
                                              'pha-đinh ${(settings.radioFading * 100).round()}%',
                                          'Noise ${(settings.radioNoise * 100).round()}% · '
                                              'fading ${(settings.radioFading * 100).round()}%',
                                        )
                                      : context.tr('Đang tắt', 'Off'),
                                ),
                                value: settings.radioEnabled,
                                onChanged: (value) => _update(
                                  settings.copyWith(radioEnabled: value),
                                ),
                              ),
                              if (settings.radioEnabled) ...[
                                AdaptiveSlider(
                                  label: context.tr('Nhiễu nền', 'Noise'),
                                  value: settings.radioNoise,
                                  min: 0,
                                  max: 1,
                                  displayScale: 100,
                                  unit: '%',
                                  onChanged: (value) => _update(
                                    settings.copyWith(radioNoise: value),
                                  ),
                                ),
                                AdaptiveSlider(
                                  label: context.tr('Pha-đinh', 'Fading'),
                                  value: settings.radioFading,
                                  min: 0,
                                  max: 1,
                                  displayScale: 100,
                                  unit: '%',
                                  onChanged: (value) => _update(
                                    settings.copyWith(radioFading: value),
                                  ),
                                ),
                                AdaptiveSlider(
                                  label: context.tr('Lẹt xẹt', 'Crackle'),
                                  value: settings.radioCrackle,
                                  min: 0,
                                  max: 1,
                                  displayScale: 100,
                                  unit: '%',
                                  onChanged: (value) => _update(
                                    settings.copyWith(radioCrackle: value),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (widget.player != null)
                          _SectionCard(
                            icon: Icons.hearing_outlined,
                            title: context.tr(
                              'Hiệu chỉnh âm thanh',
                              'Audio calibration',
                            ),
                            child: CalibrationBody(
                              player: widget.player!,
                              embedded: true,
                            ),
                          ),
                        _SectionCard(
                          icon: Icons.library_music_outlined,
                          title: context.tr(
                            'Thư viện bản điện',
                            'Transmission library',
                          ),
                          child: ListTile(
                            key: const Key('settingsOpenLibrary'),
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.folder_open_outlined),
                            title: Text(
                              context.tr(
                                '${widget.controller.data.messages.length} bản điện đã lưu',
                                '${widget.controller.data.messages.length} saved transmissions',
                              ),
                            ),
                            subtitle: Text(
                              context.tr(
                                'Lưu, dùng lại và xuất/nhập file .txt.',
                                'Save, reuse and import/export .txt files.',
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _openLibrary,
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.cleaning_services_outlined,
                          title: context.tr('Dữ liệu', 'Data'),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final summary = Text(
                                context.tr(
                                  '${widget.controller.data.attempts.length} lượt luyện '
                                      'được lưu cục bộ.',
                                  '${widget.controller.data.attempts.length} practice '
                                      'attempts stored locally.',
                                ),
                                style: theme.textTheme.bodyMedium,
                              );
                              final clear = OutlinedButton.icon(
                                key: const Key('settingsClearHistory'),
                                onPressed: _clearHistory,
                                icon: const Icon(Icons.delete_outline),
                                label: Text(
                                  context.tr('Xóa lịch sử', 'Clear history'),
                                ),
                              );
                              if (constraints.maxWidth < 420) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    summary,
                                    const SizedBox(height: 8),
                                    clear,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: summary),
                                  const SizedBox(width: 10),
                                  clear,
                                ],
                              );
                            },
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.info_outline,
                          title: context.tr('Giới thiệu', 'About'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sangmorse 0.2.6 · Apache-2.0',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.tr(
                                  'Nền tảng luyện thu Morse và thi. '
                                      'Bản quyền 2026 Sangmorse contributors.',
                                  'Morse trainer and exam platform. '
                                      'Copyright 2026 Sangmorse contributors.',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  TextButton.icon(
                                    key: const Key('aboutRepoLink'),
                                    onPressed: () => _openLink(_repositoryUrl),
                                    icon: const Icon(Icons.code, size: 18),
                                    label: const Text(
                                      'github.com/GnasValluk/Sangmorse',
                                    ),
                                  ),
                                  TextButton.icon(
                                    key: const Key('aboutReleasesLink'),
                                    onPressed: () => _openLink(_releasesUrl),
                                    icon: const Icon(
                                      Icons.new_releases_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      context.tr('Bản phát hành', 'Releases'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.tr(
                                  'Báo lỗi bảo mật qua SECURITY.md trên GitHub; '
                                      'vui lòng không mở issue công khai.',
                                  'Report security issues via SECURITY.md on '
                                      'GitHub; please do not open a public issue.',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: theme.colorScheme.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
