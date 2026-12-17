import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../data/speed_profile.dart';
import '../l10n/app_language.dart';
import 'koch_screen.dart';
import 'srs_screen.dart';

/// Local dashboard: streak, recent attempts, weak characters and SRS.
class ProgressScreen extends StatelessWidget {
  /// Creates the dashboard.
  const ProgressScreen({
    super.key,
    required this.player,
    required this.controller,
    this.onOpenSettings,
  });

  /// Shared audio player, forwarded to practice screens.
  final MorsePlayer player;

  /// Local learner profile.
  final ProgressController controller;

  /// Opens the dedicated settings tab.
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final data = controller.data;
        final now = DateTime.now();
        final theme = Theme.of(context);
        final due = data.deck.dueCount(now);
        final average = data.averageScore;
        final speedUnit = data.settings.speedUnit;
        final kochCalibration = calibrationForContent(
          kind: MessageKind.custom,
          customAlphabet: data.koch.characters.join(),
          numeralStyle: data.settings.numeralStyle,
          customSymbols: data.settings.customSymbols,
          groups: 10,
          groupSize: 3,
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(context.tr('Tiến độ', 'Progress')),
            actions: [
              const ThemeToggleButton(),
              if (onOpenSettings != null)
                IconButton(
                  key: const Key('progressOpenSettingsTab'),
                  tooltip: context.tr('Tab cài đặt', 'Settings tab'),
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.settings_outlined),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Chip(
                  avatar: const Icon(Icons.local_fire_department, size: 18),
                  label: Text(
                    context.tr(
                      '${data.streakDays(now)} ngày',
                      '${data.streakDays(now)} days',
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: AmbientBackdrop(
            intensity: 0.7,
            child: SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
                  8,
                  MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
                  32,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          data.settings.displayName.trim().isEmpty
                              ? context.tr(
                                  'Hồ sơ luyện tập',
                                  'Practice profile',
                                )
                              : context.tr(
                                  'Chào ${data.settings.displayName.trim()}',
                                  'Hello ${data.settings.displayName.trim()}',
                                ),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.tr('Lưu trên thiết bị.', 'Stored on device.'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (controller.lastError != null) ...[
                          const SizedBox(height: 12),
                          _Warning(
                            text: context.tr(
                              'Không lưu được hồ sơ: ${controller.lastError}',
                              'Could not save the profile: '
                                  '${controller.lastError}',
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        _StatsGrid(
                          streak: data.streakDays(now),
                          attempts: data.attempts.length,
                          average: average,
                          due: due,
                        ),
                        const SizedBox(height: 20),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 900;
                            final cards = [
                              _PracticeCard(
                                icon: Icons.style,
                                color: theme.colorScheme.tertiary,
                                title: context.tr(
                                  'Ôn tập ngắt quãng',
                                  'Spaced repetition',
                                ),
                                description: due == 0
                                    ? context.tr(
                                        'Hôm nay đã hết thẻ.',
                                        'No cards left today.',
                                      )
                                    : context.tr(
                                        '$due ký tự đến hạn ôn.',
                                        '$due characters are due.',
                                      ),
                                action: due == 0
                                    ? context.tr('Xem lịch', 'View schedule')
                                    : context.tr('Ôn $due thẻ', 'Review $due'),
                                onPressed: () => _openSrs(context, data),
                              ),
                              _PracticeCard(
                                icon: Icons.account_tree_outlined,
                                color: theme.colorScheme.primary,
                                title: context.tr('Lộ trình Koch', 'Koch path'),
                                description: context.tr(
                                  '${data.koch.unlockedCount}/'
                                      '${kochOrder.length} ký tự · '
                                      '${formatCalibratedSpeed(data.koch.wpm, calibration: kochCalibration, unit: speedUnit)} · '
                                      'sắp mở: ${data.koch.nextCharacter ?? 'đủ bộ'}',
                                  '${data.koch.unlockedCount}/'
                                      '${kochOrder.length} characters · '
                                      '${formatCalibratedSpeed(data.koch.wpm, calibration: kochCalibration, unit: speedUnit, english: true)} · '
                                      'next: ${data.koch.nextCharacter ?? 'complete'}',
                                ),
                                action: context.tr(
                                  'Luyện Koch',
                                  'Practice Koch',
                                ),
                                onPressed: () => _openKoch(context),
                              ),
                            ];
                            if (wide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: cards[0]),
                                  const SizedBox(width: 20),
                                  Expanded(child: cards[1]),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                cards[0],
                                const SizedBox(height: 16),
                                cards[1],
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 20),
                        _CharacterDeck(data: data, now: now),
                        const SizedBox(height: 20),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 900;
                            final weak = _WeakCharacters(data: data);
                            final history = _History(
                              attempts: data.attempts,
                              speedUnit: speedUnit,
                              onClear: controller.clearHistory,
                            );
                            if (wide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: weak),
                                  const SizedBox(width: 20),
                                  Expanded(flex: 2, child: history),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                weak,
                                const SizedBox(height: 16),
                                history,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 20),
                        _SettingsCard(controller: controller),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _openSrs(BuildContext context, ProgressData data) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SrsScreen(player: player, controller: controller),
      ),
    );
  }

  void _openKoch(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => KochScreen(player: player, controller: controller),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({
    required this.streak,
    required this.attempts,
    required this.average,
    required this.due,
  });

  final int streak;
  final int attempts;
  final double? average;
  final int due;

  @override
  Widget build(BuildContext context) {
    final stats = [
      (
        icon: Icons.local_fire_department,
        label: context.tr('Chuỗi ngày', 'Day streak'),
        value: '$streak',
      ),
      (
        icon: Icons.fact_check_outlined,
        label: context.tr('Lượt luyện', 'Attempts'),
        value: '$attempts',
      ),
      (
        icon: Icons.percent,
        label: context.tr('Điểm trung bình', 'Average score'),
        value: average == null ? '—' : average!.toStringAsFixed(0),
      ),
      (
        icon: Icons.style_outlined,
        label: context.tr('Thẻ đến hạn', 'Cards due'),
        value: '$due',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 780 ? 4 : 2;
        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final stat in stats)
              SizedBox(
                width: width,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          stat.icon,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                stat.value,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                stat.label,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PracticeCard extends StatelessWidget {
  const _PracticeCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
    required this.action,
    required this.onPressed,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String description;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 14 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: onPressed,
              icon: const Icon(Icons.play_arrow),
              label: Text(action),
            ),
          ],
        ),
      ),
    );
  }
}

class _CharacterDeck extends StatelessWidget {
  const _CharacterDeck({required this.data, required this.now});

  final ProgressData data;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cards = {for (final card in data.deck.cards) card.character: card};
    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 14 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.grid_view, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr('Bản đồ ký tự', 'Character map'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  context.tr(
                    '${data.deck.masteredCount} đã thuộc',
                    '${data.deck.masteredCount} mastered',
                  ),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              context.tr(
                'Xanh thuộc · Vàng đến hạn · Xám chờ',
                'Green mastered · Amber due · Grey waiting',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final character in kochOrder)
                  _DeckCell(
                    character: character,
                    card: cards[character],
                    now: now,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DeckCell extends StatelessWidget {
  const _DeckCell({
    required this.character,
    required this.card,
    required this.now,
  });

  final String character;
  final SrsCard? card;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mastered = card?.isMastered ?? false;
    final due = card?.isDue(now) ?? true;
    final dark = theme.brightness == Brightness.dark;
    final color = mastered
        ? (dark ? AppColors.greenBright : AppColors.green)
        : due
        ? theme.colorScheme.tertiary
        : theme.colorScheme.outlineVariant;
    return Tooltip(
      message: mastered
          ? context.tr('$character · đã thuộc', '$character · mastered')
          : due
          ? context.tr('$character · đến hạn', '$character · due')
          : context.tr('$character · chờ đến hạn', '$character · waiting'),
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Text(
          character,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _WeakCharacters extends StatelessWidget {
  const _WeakCharacters({required this.data});

  final ProgressData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = data.weakCharacters.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(8).toList();

    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 14 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber, color: theme.colorScheme.tertiary),
                const SizedBox(width: 8),
                Text(
                  context.tr('Ký tự yếu', 'Weak characters'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (top.isEmpty)
              Text(
                context.tr(
                  'Chưa đủ dữ liệu. Hoàn thành vài lượt luyện để xem nhầm lẫn.',
                  'Not enough data. Finish a few attempts to see confusions.',
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in top)
                    Chip(
                      avatar: const Icon(Icons.close, size: 16),
                      label: Text('${entry.key} ×${entry.value}'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({
    required this.attempts,
    required this.speedUnit,
    required this.onClear,
  });

  final List<PracticeAttempt> attempts;
  final SpeedUnit speedUnit;
  final Future<void> Function() onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 14 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.history, color: theme.colorScheme.secondary),
                const SizedBox(width: 8),
                Text(
                  context.tr('Lịch sử gần đây', 'Recent history'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (attempts.isNotEmpty)
                  TextButton.icon(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(
                            context.tr('Xóa lịch sử?', 'Clear history?'),
                          ),
                          content: Text(
                            context.tr(
                              'Các lượt luyện sẽ bị xóa khỏi thiết bị. '
                                  'Thẻ ôn tập và lộ trình Koch được giữ lại.',
                              'Practice attempts will be removed. SRS cards and '
                                  'Koch progress are kept.',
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
                      if (confirmed == true) await onClear();
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(context.tr('Xóa', 'Clear')),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (attempts.isEmpty)
              Text(
                context.tr(
                  'Chưa có lượt luyện nào. Bắt đầu ở tab Luyện tập.',
                  'No attempts yet. Start in the Train tab.',
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              Column(
                children: [
                  for (final attempt in attempts.take(6))
                    _HistoryRow(attempt: attempt, speedUnit: speedUnit),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.attempt, required this.speedUnit});

  final PracticeAttempt attempt;
  final SpeedUnit speedUnit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final local = attempt.at.toLocal();
    final date =
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attempt.target,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: AppTheme.monoFamily,
                    letterSpacing: 1,
                  ),
                ),
                Text(
                  '$date · '
                  '${formatSpeed(attempt.wpm, unit: speedUnit, english: context.isEnglish)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${attempt.score}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: attempt.passed
                  ? (theme.brightness == Brightness.dark
                        ? AppColors.greenBright
                        : AppColors.green)
                  : (theme.brightness == Brightness.dark
                        ? AppColors.redBright
                        : AppColors.red),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatefulWidget {
  const _SettingsCard({required this.controller});

  final ProgressController controller;

  @override
  State<_SettingsCard> createState() => _SettingsCardState();
}

class _SettingsCardState extends State<_SettingsCard> {
  late final TextEditingController _name = TextEditingController(
    text: widget.controller.data.settings.displayName,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 14 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.person_outline, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  context.tr('Hồ sơ', 'Profile'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('profileName'),
              controller: _name,
              decoration: InputDecoration(
                labelText: context.tr('Tên hiển thị', 'Display name'),
                hintText: context.tr('Không bắt buộc', 'Optional'),
                prefixIcon: const Icon(Icons.badge_outlined),
              ),
              onSubmitted: _saveName,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _saveName,
              icon: const Icon(Icons.save_outlined),
              label: Text(context.tr('Lưu hồ sơ', 'Save profile')),
            ),
          ],
        ),
      ),
    );
  }

  void _saveName([String? _]) {
    final settings = widget.controller.data.settings.copyWith(
      displayName: _name.text.trim(),
    );
    widget.controller.updateSettings(settings);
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
}

class _Warning extends StatelessWidget {
  const _Warning({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber, color: theme.colorScheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
