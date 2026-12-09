import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';

import '../data/custom_symbols.dart';
import '../l10n/app_language.dart';

/// Result returned by [CustomSymbolDialog] when the learner saves an entry.
typedef CustomSymbolResult = ({String symbol, String pattern});

/// Editor for a learner-defined Morse signal.
///
/// The same dialog is used by the settings tab and by the alphabet table. It
/// can add a new symbol, override an existing ITU signal, and warns when two
/// symbols would share one signal.
class CustomSymbolDialog extends StatefulWidget {
  /// Creates the dialog.
  const CustomSymbolDialog({
    super.key,
    required this.symbol,
    required this.pattern,
    required this.numeralStyle,
    required this.customSymbols,
  });

  /// Symbol being edited, or `null` when adding a new one.
  final String? symbol;

  /// Current custom pattern for [symbol], if any.
  final String? pattern;

  /// Digit style that selects the base alphabet.
  final NumeralStyle numeralStyle;

  /// All persisted custom entries.
  final Map<String, String> customSymbols;

  @override
  State<CustomSymbolDialog> createState() => _CustomSymbolDialogState();
}

class _CustomSymbolDialogState extends State<CustomSymbolDialog> {
  late final TextEditingController _symbolController = TextEditingController(
    text: widget.symbol ?? '',
  );
  late final TextEditingController _patternController = TextEditingController(
    text: widget.pattern ?? '',
  );

  @override
  void dispose() {
    _symbolController.dispose();
    _patternController.dispose();
    super.dispose();
  }

  String? _conflictFor(String nextSymbol, String nextPattern) {
    final proposed = <String, String>{
      for (final entry in widget.customSymbols.entries)
        if (entry.key != widget.symbol) entry.key: entry.value,
      nextSymbol: nextPattern,
    };
    final alphabet = alphabetFor(widget.numeralStyle, customSymbols: proposed);
    return conflictingSymbol(alphabet, nextPattern, except: nextSymbol);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = baseAlphabetFor(widget.numeralStyle);
    final symbol = normalizeCustomSymbol(_symbolController.text);
    final pattern = normalizeMorsePattern(_patternController.text);

    String? error;
    String info = '';
    String? warning;
    if (symbol == null) {
      error = context.tr(
        'Ký hiệu phải là đúng một ký tự, ví dụ A, Đ hoặc #.',
        'The symbol must be exactly one character, for example A, D or #.',
      );
    } else if (pattern == null) {
      error = context.tr(
        'Tín hiệu chỉ dùng dấu chấm (.) và gạch (-), tối đa 16 phần tử.',
        'The signal may only use dots (.) and dashes (-), at most 16 elements.',
      );
    } else {
      final basePattern = base.codeFor(symbol);
      if (basePattern != null) {
        info = basePattern == pattern
            ? context.tr(
                '$symbol vẫn giữ tín hiệu chuẩn $basePattern.',
                '$symbol keeps the standard $basePattern signal.',
              )
            : context.tr(
                'Ghi đè $symbol · tín hiệu chuẩn là $basePattern.',
                'Overrides $symbol · standard signal is $basePattern.',
              );
      }
      final other = _conflictFor(symbol, pattern);
      if (other != null) {
        warning = context.tr(
          'Tín hiệu $pattern đã được dùng cho $other.',
          'The $pattern signal is already used by $other.',
        );
      }
    }

    return AlertDialog(
      title: Text(
        widget.symbol == null
            ? context.tr('Thêm ký hiệu', 'Add a symbol')
            : context.tr('Sửa ký hiệu', 'Edit symbol'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('customSymbolName'),
              controller: _symbolController,
              autofocus: widget.symbol == null,
              maxLength: 2,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: context.tr(
                  'Ký hiệu (một ký tự)',
                  'Symbol (one character)',
                ),
                hintText: context.tr('Ví dụ: A, Đ, #', 'E.g. A, D, #'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('customSymbolPattern'),
              controller: _patternController,
              autofocus: widget.symbol != null,
              decoration: InputDecoration(
                labelText: context.tr('Tín hiệu Morse', 'Morse signal'),
                hintText: '.- -... ...--',
                helperText: context.tr(
                  'Dùng . và - (hoặc · và −).',
                  'Use . and - (or · and −).',
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (info.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                info,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (warning != null) ...[
              const SizedBox(height: 8),
              Text(
                warning,
                key: const Key('customSymbolWarning'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error,
                key: const Key('customSymbolError'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Hủy', 'Cancel')),
        ),
        FilledButton(
          key: const Key('customSymbolSave'),
          onPressed: () async {
            final nextSymbol = normalizeCustomSymbol(_symbolController.text);
            final nextPattern = normalizeMorsePattern(_patternController.text);
            if (nextSymbol == null || nextPattern == null) {
              setState(() {});
              return;
            }
            final other = _conflictFor(nextSymbol, nextPattern);
            if (other != null) {
              final proceed = await showDialog<bool>(
                context: context,
                builder: (confirmContext) => AlertDialog(
                  title: Text(
                    context.tr('Tín hiệu bị trùng', 'Duplicate signal'),
                  ),
                  content: Text(
                    context.tr(
                      'Tín hiệu "$nextPattern" đã được dùng cho "$other". Hai '
                          'ký hiệu cùng tín hiệu sẽ gây nhầm lẫn khi thu. Vẫn '
                          'lưu?',
                      'The signal "$nextPattern" is already used by "$other". '
                          'Two symbols with the same signal are ambiguous when '
                          'copying. Save anyway?',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(confirmContext).pop(false),
                      child: Text(context.tr('Quay lại', 'Go back')),
                    ),
                    FilledButton(
                      key: const Key('customSymbolConfirmDuplicate'),
                      onPressed: () => Navigator.of(confirmContext).pop(true),
                      child: Text(context.tr('Vẫn lưu', 'Save anyway')),
                    ),
                  ],
                ),
              );
              if (proceed != true) return;
            }
            if (!context.mounted) return;
            Navigator.of(
              context,
            ).pop((symbol: nextSymbol, pattern: nextPattern));
          },
          child: Text(context.tr('Lưu', 'Save')),
        ),
      ],
    );
  }
}
