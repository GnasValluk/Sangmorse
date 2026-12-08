import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../l10n/app_language.dart';
import 'message_library_screen.dart';

/// Full-page settings tab: language, appearance, profile, audio and library.
class SettingsScreen extends StatefulWidget {
  /// Creates the settings screen.
  const SettingsScreen({
    super.key,
    required this.controller,
    this.onUseMessage,
  });

  /// Local learner profile.
  final ProgressController controller;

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
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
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
                        const SizedBox(height: 18),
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
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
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
                                    prefixIcon: const Icon(
                                      Icons.badge_outlined,
                                    ),
                                  ),
                                  onSubmitted: (_) => _saveName(),
                                ),
                              ),
                              const SizedBox(width: 10),
                              FilledButton.icon(
                                onPressed: _saveName,
                                icon: const Icon(Icons.save_outlined),
                                label: Text(context.tr('Lưu', 'Save')),
                              ),
                            ],
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.speed,
                          title: context.tr('Tốc độ & âm sắc', 'Speed & tone'),
                          child: Column(
                            children: [
                              _SliderRow(
                                label: context.tr('Tốc độ', 'Speed'),
                                value: '${settings.wpm.round()} WPM',
                                child: Slider(
                                  key: const Key('settingsWpm'),
                                  value: settings.wpm,
                                  min: 10,
                                  max: 40,
                                  divisions: 60,
                                  label: '${settings.wpm.round()} WPM',
                                  onChanged: (value) => _update(
                                    settings.copyWith(
                                      wpm: value,
                                      farnsworthWpm: settings.farnsworthWpm
                                          .clamp(5.0, value)
                                          .toDouble(),
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                formatCharactersPerMinute(settings.wpm),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              _SliderRow(
                                label: context.tr('Âm sắc', 'Tone'),
                                value: '${settings.toneHz.round()} Hz',
                                child: Slider(
                                  key: const Key('settingsTone'),
                                  value: settings.toneHz,
                                  min: 400,
                                  max: 1000,
                                  divisions: 12,
                                  label: '${settings.toneHz.round()} Hz',
                                  onChanged: (value) =>
                                      _update(settings.copyWith(toneHz: value)),
                                ),
                              ),
                            ],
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
                                _SliderRow(
                                  label: context.tr('Hiệu dụng', 'Effective'),
                                  value:
                                      '${settings.farnsworthWpm.round()} WPM',
                                  child: Slider(
                                    value: settings.farnsworthWpm,
                                    min: 5,
                                    max: settings.wpm,
                                    divisions: 35,
                                    label:
                                        '${settings.farnsworthWpm.round()} WPM',
                                    onChanged: (value) => _update(
                                      settings.copyWith(farnsworthWpm: value),
                                    ),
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
                                        'giáo viên mở trên LAN luôn giữ kín đáp án.',
                                    'Applies to self-tests only. Teacher-hosted LAN '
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
                                _SliderRow(
                                  label: context.tr('Nhiễu nền', 'Noise'),
                                  value:
                                      '${(settings.radioNoise * 100).round()}%',
                                  child: Slider(
                                    value: settings.radioNoise,
                                    onChanged: (value) => _update(
                                      settings.copyWith(radioNoise: value),
                                    ),
                                  ),
                                ),
                                _SliderRow(
                                  label: context.tr('Pha-đinh', 'Fading'),
                                  value:
                                      '${(settings.radioFading * 100).round()}%',
                                  child: Slider(
                                    value: settings.radioFading,
                                    onChanged: (value) => _update(
                                      settings.copyWith(radioFading: value),
                                    ),
                                  ),
                                ),
                                _SliderRow(
                                  label: context.tr('Lẹt xẹt', 'Crackle'),
                                  value:
                                      '${(settings.radioCrackle * 100).round()}%',
                                  child: Slider(
                                    value: settings.radioCrackle,
                                    onChanged: (value) => _update(
                                      settings.copyWith(radioCrackle: value),
                                    ),
                                  ),
                                ),
                              ],
                            ],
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
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  context.tr(
                                    '${widget.controller.data.attempts.length} lượt luyện '
                                        'được lưu cục bộ.',
                                    '${widget.controller.data.attempts.length} practice '
                                        'attempts stored locally.',
                                  ),
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                              OutlinedButton.icon(
                                key: const Key('settingsClearHistory'),
                                onPressed: _clearHistory,
                                icon: const Icon(Icons.delete_outline),
                                label: Text(
                                  context.tr('Xóa lịch sử', 'Clear history'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _SectionCard(
                          icon: Icons.info_outline,
                          title: context.tr('Giới thiệu', 'About'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sangmorse 0.1.5 · Apache-2.0',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.tr(
                                  'Nền tảng luyện thu Morse và thi LAN. '
                                      'Bản quyền 2026 Sangmorse contributors.',
                                  'Morse trainer and LAN exam platform. '
                                      'Copyright 2026 Sangmorse contributors.',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 10),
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
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: theme.colorScheme.primary, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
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

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.child,
  });

  final String label;
  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: child),
        SizedBox(
          width: 72,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
