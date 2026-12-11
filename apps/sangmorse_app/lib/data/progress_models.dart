import 'package:audio_engine/audio_engine.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import 'custom_symbols.dart';

/// One completed training attempt, stored locally on the device.
final class PracticeAttempt {
  /// Creates an attempt.
  const PracticeAttempt({
    required this.id,
    required this.at,
    required this.target,
    required this.input,
    required this.score,
    required this.wpm,
    required this.toneHz,
    this.farnsworth = false,
    this.farnsworthWpm,
    this.confusion = const {},
    this.mode = 'practice',
  });

  /// Creates an attempt from persisted JSON.
  factory PracticeAttempt.fromJson(Map<String, Object?> json) {
    return PracticeAttempt(
      id: (json['id'] ?? '').toString(),
      at: DateTime.tryParse((json['at'] ?? '').toString()) ?? DateTime.now(),
      target: (json['target'] ?? '').toString(),
      input: (json['input'] ?? '').toString(),
      score: _int(json['score']),
      wpm: _double(json['wpm']),
      toneHz: _double(json['toneHz']),
      farnsworth: json['farnsworth'] == true,
      farnsworthWpm: json['farnsworthWpm'] == null
          ? null
          : _double(json['farnsworthWpm']),
      confusion: {
        for (final entry in _map(json['confusion']).entries)
          entry.key: _int(entry.value),
      },
      mode: (json['mode'] ?? 'practice').toString(),
    );
  }

  /// Stable identifier, also used by the history list.
  final String id;

  /// When the attempt was scored.
  final DateTime at;

  /// Generated target text.
  final String target;

  /// What the learner typed.
  final String input;

  /// Score in `0..100`.
  final int score;

  /// Character speed used for the attempt.
  final double wpm;

  /// Tone frequency in Hz.
  final double toneHz;

  /// Whether Farnsworth spacing was enabled.
  final bool farnsworth;

  /// Effective Farnsworth speed, if enabled.
  final double? farnsworthWpm;

  /// Confusion counts keyed as `expected->typed` or `expected->·`.
  final Map<String, int> confusion;

  /// Where the attempt came from, e.g. `practice`, `koch` or `self_test`.
  final String mode;

  /// Whether the attempt met the 90% pass threshold.
  bool get passed => score >= 90;

  /// Persisted JSON representation.
  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'target': target,
    'input': input,
    'score': score,
    'wpm': wpm,
    'toneHz': toneHz,
    'farnsworth': farnsworth,
    'farnsworthWpm': farnsworthWpm,
    'confusion': confusion,
    'mode': mode,
  };
}

/// Setup used when a timed self-test is saved in the transmission library.
///
/// A saved test keeps both the generated target text (in [SavedMessage.text])
/// and the learner's setup, so replaying it later starts with the same groups,
/// clock, replays, content type and keying parameters.
final class SelfTestConfig {
  /// Creates a saved self-test setup.
  const SelfTestConfig({
    this.groups = 50,
    this.timeLimitMinutes = 8,
    this.replays = 1,
    this.kind = MessageKind.letters,
    this.numeralStyle = NumeralStyle.full,
    this.wpm = 20,
    this.toneHz = 650,
  });

  /// Creates a setup from persisted JSON.
  factory SelfTestConfig.fromJson(Map<String, Object?> json) {
    return SelfTestConfig(
      groups: _int(json['groups'], fallback: 50).clamp(5, 200).toInt(),
      timeLimitMinutes: _int(
        json['timeLimitMinutes'],
        fallback: 8,
      ).clamp(1, 30).toInt(),
      replays: _int(json['replays'], fallback: 1).clamp(0, 3).toInt(),
      kind: _messageKind(json['kind']),
      numeralStyle: NumeralStyle.fromName(json['numeralStyle'] as String?),
      wpm: _double(json['wpm'], fallback: 20).clamp(15.0, 50.0).toDouble(),
      toneHz: _double(
        json['toneHz'],
        fallback: 650,
      ).clamp(400.0, 1500.0).toDouble(),
    );
  }

  /// Number of groups in the test.
  final int groups;

  /// Time limit in minutes.
  final int timeLimitMinutes;

  /// Replays allowed while the clock runs.
  final int replays;

  /// Content pool used to generate the test.
  final MessageKind kind;

  /// Digit style used by the target and the answer comparison.
  final NumeralStyle numeralStyle;

  /// Character speed used for the attempt.
  final double wpm;

  /// Tone frequency in Hz.
  final double toneHz;

  /// Persisted JSON representation.
  Map<String, Object?> toJson() => {
    'groups': groups,
    'timeLimitMinutes': timeLimitMinutes,
    'replays': replays,
    'kind': kind.name,
    'numeralStyle': numeralStyle.name,
    'wpm': wpm,
    'toneHz': toneHz,
  };
}

/// One transmission saved in the local library.
final class SavedMessage {
  /// Creates a saved transmission.
  const SavedMessage({
    required this.id,
    required this.name,
    required this.text,
    required this.createdAt,
    this.selfTest,
  });

  /// Creates a message from persisted JSON.
  factory SavedMessage.fromJson(Map<String, Object?> json) {
    final selfTest = json['selfTest'];
    return SavedMessage(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      text: (json['text'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      selfTest: selfTest is Map
          ? SelfTestConfig.fromJson(_map(selfTest))
          : null,
    );
  }

  /// Stable identifier.
  final String id;

  /// Human readable label, editable by the learner.
  final String name;

  /// Transmissions body without the `=` and `+` markers.
  final String text;

  /// When the transmission was saved.
  final DateTime createdAt;

  /// Saved self-test setup, or `null` for a plain transmission.
  final SelfTestConfig? selfTest;

  /// Returns a copy with the given changes.
  SavedMessage copyWith({
    String? name,
    String? text,
    SelfTestConfig? selfTest,
  }) => SavedMessage(
    id: id,
    name: name ?? this.name,
    text: text ?? this.text,
    createdAt: createdAt,
    selfTest: selfTest ?? this.selfTest,
  );

  /// Persisted JSON representation.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'text': text,
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (selfTest != null) 'selfTest': selfTest!.toJson(),
  };
}

/// Control style used by the live speed and tone adjustments.
enum LiveControlStyle {
  /// Minus and plus buttons around a centred value.
  stepper('stepper'),

  /// Continuous slider with an editable value.
  slider('slider');

  const LiveControlStyle(this.storageName);

  /// Value persisted in the learner profile.
  final String storageName;

  /// Reads a persisted style, falling back to the stepper.
  static LiveControlStyle fromName(String? name) {
    return switch (name) {
      'slider' => LiveControlStyle.slider,
      _ => LiveControlStyle.stepper,
    };
  }
}

/// Whether the quick self-test is shown on the practice card.
enum QuickSelfTestVisibility {
  /// Desktop shows it, phones hide it.
  auto('auto'),

  /// Always show the quick self-test.
  show('show'),

  /// Always hide it and keep only the timed-test and exam shortcuts.
  hide('hide');

  const QuickSelfTestVisibility(this.storageName);

  /// Value persisted in the learner profile.
  final String storageName;

  /// Reads a persisted value, falling back to automatic visibility.
  static QuickSelfTestVisibility fromName(String? name) {
    return switch (name) {
      'show' => QuickSelfTestVisibility.show,
      'hide' => QuickSelfTestVisibility.hide,
      _ => QuickSelfTestVisibility.auto,
    };
  }
}

/// Learner settings that should survive an app restart.
final class LearnerSettings {
  /// Creates settings.
  const LearnerSettings({
    this.displayName = '',
    this.wpm = 20,
    this.toneHz = 650,
    this.farnsworth = false,
    this.farnsworthWpm = 12,
    this.numeralStyle = NumeralStyle.full,
    this.customSymbols = const {},
    this.radioEnabled = false,
    this.radioNoise = 0.35,
    this.radioFading = 0.28,
    this.radioCrackle = 0.22,
    this.radioBandwidth = 2600,
    this.radioDrive = 0.18,
    this.slowSignalsEnabled = true,
    this.slowSignalSymbols = const {'=', '+'},
    this.slowSignalPercent = 50,
    this.themeMode = 'system',
    this.language = 'vi',
    this.speedUnit = SpeedUnit.charactersPerMinute,
    this.liveControlStyle = LiveControlStyle.stepper,
    this.quickSelfTest = QuickSelfTestVisibility.auto,
    this.revealAnswersDuringTest = true,
    this.revealAnswersAfterTest = true,
    this.selfTestGroups = 50,
    this.selfTestMinutes = 8,
    this.selfTestReplays = 1,
    this.selfTestKind = MessageKind.letters,
  });

  /// Creates settings from persisted JSON.
  factory LearnerSettings.fromJson(Map<String, Object?> json) {
    final wpm = _double(json['wpm'], fallback: 20).clamp(5.0, 40.0).toDouble();
    final farnsworthWpm = _double(
      json['farnsworthWpm'],
      fallback: 12,
    ).clamp(5.0, wpm).toDouble();
    return LearnerSettings(
      displayName: (json['displayName'] ?? '').toString(),
      wpm: wpm,
      toneHz: _double(
        json['toneHz'],
        fallback: 650,
      ).clamp(400.0, 1500.0).toDouble(),
      farnsworth: json['farnsworth'] == true,
      farnsworthWpm: farnsworthWpm,
      numeralStyle: NumeralStyle.fromName(json['numeralStyle'] as String?),
      customSymbols: normalizeCustomSymbols({
        for (final entry in _map(json['customSymbols']).entries)
          entry.key: entry.value.toString(),
      }),
      radioEnabled: json['radioEnabled'] == true,
      radioNoise: _double(
        json['radioNoise'],
        fallback: 0.35,
      ).clamp(0.0, 1.0).toDouble(),
      radioFading: _double(
        json['radioFading'],
        fallback: 0.28,
      ).clamp(0.0, 1.0).toDouble(),
      radioCrackle: _double(
        json['radioCrackle'],
        fallback: 0.22,
      ).clamp(0.0, 1.0).toDouble(),
      radioBandwidth: _double(
        json['radioBandwidth'],
        fallback: 2600,
      ).clamp(800.0, 6000.0).toDouble(),
      radioDrive: _double(
        json['radioDrive'],
        fallback: 0.18,
      ).clamp(0.0, 1.0).toDouble(),
      slowSignalsEnabled: json['slowSignalsEnabled'] != false,
      slowSignalSymbols: _slowSymbols(json['slowSignalSymbols']),
      slowSignalPercent: _double(
        json['slowSignalPercent'],
        fallback: 50,
      ).clamp(0.0, 80.0).toDouble(),
      themeMode: switch ((json['themeMode'] ?? 'system').toString()) {
        'light' => 'light',
        'dark' => 'dark',
        _ => 'system',
      },
      language: switch ((json['language'] ?? 'vi').toString()) {
        'en' => 'en',
        _ => 'vi',
      },
      speedUnit: SpeedUnit.fromName(json['speedUnit']?.toString()),
      liveControlStyle: LiveControlStyle.fromName(
        json['liveControlStyle']?.toString(),
      ),
      quickSelfTest: QuickSelfTestVisibility.fromName(
        json['quickSelfTest']?.toString(),
      ),
      revealAnswersDuringTest: json['revealAnswersDuringTest'] != false,
      revealAnswersAfterTest: json['revealAnswersAfterTest'] != false,
      selfTestGroups: _int(
        json['selfTestGroups'],
        fallback: 50,
      ).clamp(5, 200).toInt(),
      selfTestMinutes: _int(
        json['selfTestMinutes'],
        fallback: 8,
      ).clamp(1, 30).toInt(),
      selfTestReplays: _int(
        json['selfTestReplays'],
        fallback: 1,
      ).clamp(0, 3).toInt(),
      selfTestKind: _messageKind(json['selfTestKind']),
    );
  }

  /// Optional learner name shown on the dashboard.
  final String displayName;

  /// Character speed.
  final double wpm;

  /// Tone frequency.
  final double toneHz;

  /// Whether Farnsworth spacing is enabled.
  final bool farnsworth;

  /// Effective Farnsworth speed.
  final double farnsworthWpm;

  /// Digit style used for bản điện previews and generated exercises.
  final NumeralStyle numeralStyle;

  /// Learner-defined Morse symbols and overrides, keyed by character.
  final Map<String, String> customSymbols;

  /// Whether the shortwave receiver simulation is active.
  final bool radioEnabled;

  /// Background static level.
  final double radioNoise;

  /// QSB fading depth.
  final double radioFading;

  /// Atmospheric crackle level.
  final double radioCrackle;

  /// Receiver bandwidth in Hz.
  final double radioBandwidth;

  /// Receiver saturation amount.
  final double radioDrive;

  /// Whether selected symbols are keyed more slowly than the current speed.
  final bool slowSignalsEnabled;

  /// Characters whose own keying is stretched.
  final Set<String> slowSignalSymbols;

  /// Extra keying time for [slowSignalSymbols], in percent (`0`–`80`).
  final double slowSignalPercent;

  /// Persisted appearance preference: `system`, `light` or `dark`.
  final String themeMode;

  /// Persisted interface language: `vi` or `en`.
  final String language;

  /// Unit used for every speed readout.
  final SpeedUnit speedUnit;

  /// Whether live speed/tone changes use sliders or minus/plus buttons.
  final LiveControlStyle liveControlStyle;

  /// Whether the practice card shows the embedded quick self-test.
  final QuickSelfTestVisibility quickSelfTest;

  /// Whether a self-test may show the answer while its timer is running.
  ///
  /// Teacher-hosted LAN exams never reveal answers: the answer stays on the
  /// exam server and is never sent to the candidate device.
  final bool revealAnswersDuringTest;

  /// Whether the answer and per-character diff are shown after a self-test.
  final bool revealAnswersAfterTest;

  /// Remembered number of groups in the timed self-test.
  final int selfTestGroups;

  /// Remembered time limit in minutes for the timed self-test.
  final int selfTestMinutes;

  /// Remembered number of replays in the timed self-test.
  final int selfTestReplays;

  /// Remembered content pool for the timed self-test.
  final MessageKind selfTestKind;

  /// Receiver settings in the form used by the audio engine.
  RadioConfig get radioConfig => RadioConfig(
    enabled: radioEnabled,
    noise: radioNoise,
    fading: radioFading,
    crackle: radioCrackle,
    bandwidthHz: radioBandwidth,
    drive: radioDrive,
  );

  /// Persisted JSON representation.
  Map<String, Object?> toJson() => {
    'displayName': displayName,
    'wpm': wpm,
    'toneHz': toneHz,
    'farnsworth': farnsworth,
    'farnsworthWpm': farnsworthWpm,
    'numeralStyle': numeralStyle.name,
    'customSymbols': customSymbols,
    'radioEnabled': radioEnabled,
    'radioNoise': radioNoise,
    'radioFading': radioFading,
    'radioCrackle': radioCrackle,
    'radioBandwidth': radioBandwidth,
    'radioDrive': radioDrive,
    'slowSignalsEnabled': slowSignalsEnabled,
    'slowSignalSymbols': slowSignalSymbols.toList()..sort(),
    'slowSignalPercent': slowSignalPercent,
    'themeMode': themeMode,
    'language': language,
    'speedUnit': speedUnit.storageName,
    'liveControlStyle': liveControlStyle.storageName,
    'quickSelfTest': quickSelfTest.storageName,
    'revealAnswersDuringTest': revealAnswersDuringTest,
    'revealAnswersAfterTest': revealAnswersAfterTest,
    'selfTestGroups': selfTestGroups,
    'selfTestMinutes': selfTestMinutes,
    'selfTestReplays': selfTestReplays,
    'selfTestKind': selfTestKind.name,
  };

  /// Returns a copy with the given changes.
  LearnerSettings copyWith({
    String? displayName,
    double? wpm,
    double? toneHz,
    bool? farnsworth,
    double? farnsworthWpm,
    NumeralStyle? numeralStyle,
    Map<String, String>? customSymbols,
    bool? radioEnabled,
    double? radioNoise,
    double? radioFading,
    double? radioCrackle,
    double? radioBandwidth,
    double? radioDrive,
    bool? slowSignalsEnabled,
    Set<String>? slowSignalSymbols,
    double? slowSignalPercent,
    String? themeMode,
    String? language,
    SpeedUnit? speedUnit,
    LiveControlStyle? liveControlStyle,
    QuickSelfTestVisibility? quickSelfTest,
    bool? revealAnswersDuringTest,
    bool? revealAnswersAfterTest,
    int? selfTestGroups,
    int? selfTestMinutes,
    int? selfTestReplays,
    MessageKind? selfTestKind,
  }) {
    return LearnerSettings(
      displayName: displayName ?? this.displayName,
      wpm: wpm ?? this.wpm,
      toneHz: toneHz ?? this.toneHz,
      farnsworth: farnsworth ?? this.farnsworth,
      farnsworthWpm: farnsworthWpm ?? this.farnsworthWpm,
      numeralStyle: numeralStyle ?? this.numeralStyle,
      customSymbols: customSymbols ?? this.customSymbols,
      radioEnabled: radioEnabled ?? this.radioEnabled,
      radioNoise: radioNoise ?? this.radioNoise,
      radioFading: radioFading ?? this.radioFading,
      radioCrackle: radioCrackle ?? this.radioCrackle,
      radioBandwidth: radioBandwidth ?? this.radioBandwidth,
      radioDrive: radioDrive ?? this.radioDrive,
      slowSignalsEnabled: slowSignalsEnabled ?? this.slowSignalsEnabled,
      slowSignalSymbols: slowSignalSymbols ?? this.slowSignalSymbols,
      slowSignalPercent: slowSignalPercent ?? this.slowSignalPercent,
      themeMode: themeMode ?? this.themeMode,
      language: language ?? this.language,
      speedUnit: speedUnit ?? this.speedUnit,
      liveControlStyle: liveControlStyle ?? this.liveControlStyle,
      quickSelfTest: quickSelfTest ?? this.quickSelfTest,
      revealAnswersDuringTest:
          revealAnswersDuringTest ?? this.revealAnswersDuringTest,
      revealAnswersAfterTest:
          revealAnswersAfterTest ?? this.revealAnswersAfterTest,
      selfTestGroups: selfTestGroups ?? this.selfTestGroups,
      selfTestMinutes: selfTestMinutes ?? this.selfTestMinutes,
      selfTestReplays: selfTestReplays ?? this.selfTestReplays,
      selfTestKind: selfTestKind ?? this.selfTestKind,
    );
  }
}

/// Everything the trainer persists locally.
final class ProgressData {
  /// Creates persisted progress.
  ProgressData({
    required this.settings,
    required this.attempts,
    required this.deck,
    required this.koch,
    this.messages = const [],
  });

  /// Creates a fresh profile.
  factory ProgressData.initial(DateTime now) {
    return ProgressData(
      settings: const LearnerSettings(),
      attempts: const [],
      deck: SrsDeck.fromCharacters(kochOrder, now),
      koch: KochState(),
    );
  }

  /// Creates progress from persisted JSON, tolerating missing fields.
  factory ProgressData.fromJson(Map<String, Object?> json, DateTime now) {
    final settings = LearnerSettings.fromJson(_map(json['settings']));
    final attempts = [
      for (final item in _list(json['attempts']))
        if (item is Map<String, Object?>) PracticeAttempt.fromJson(item),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final cards = [
      for (final item in _list(json['cards']))
        if (item is Map<String, Object?>) _cardFromJson(item),
    ].whereType<SrsCard>().toList();
    final koch = _kochFromJson(_map(json['koch']));
    final messages = [
      for (final item in _list(json['messages']))
        if (item is Map<String, Object?>)
          if ((item['text'] ?? '').toString().trim().isNotEmpty)
            SavedMessage.fromJson(item),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return ProgressData(
      settings: settings,
      attempts: List.unmodifiable(attempts),
      deck: SrsDeck(
        cards.isEmpty
            ? [
                for (final character in kochOrder)
                  SrsCard.newCard(character, now),
              ]
            : cards,
      ),
      koch: koch,
      messages: List.unmodifiable(messages),
    );
  }

  /// Persisted settings.
  final LearnerSettings settings;

  /// Attempts, newest first.
  final List<PracticeAttempt> attempts;

  /// Spaced-repetition deck.
  final SrsDeck deck;

  /// Koch progression state.
  final KochState koch;

  /// Saved transmissions, newest first.
  final List<SavedMessage> messages;

  /// Persisted JSON representation.
  Map<String, Object?> toJson() => {
    'version': 4,
    'settings': settings.toJson(),
    'attempts': [for (final attempt in attempts) attempt.toJson()],
    'cards': [for (final card in deck.cards) _cardToJson(card)],
    'koch': {
      'unlockedCount': koch.unlockedCount,
      'wpm': koch.wpm,
      'highAccuracyStreak': koch.highAccuracyStreak,
    },
    'messages': [for (final message in messages) message.toJson()],
  };

  /// Number of days in a row with at least one attempt.
  int streakDays(DateTime now) {
    if (attempts.isEmpty) return 0;
    final days = {for (final attempt in attempts) _dayKey(attempt.at)};
    var cursor = DateTime(now.year, now.month, now.day);
    if (!days.contains(_dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!days.contains(_dayKey(cursor))) return 0;
    }
    var streak = 0;
    while (days.contains(_dayKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Average score across all attempts, or `null` when there are none.
  double? get averageScore {
    if (attempts.isEmpty) return null;
    final total = attempts.fold<int>(0, (sum, attempt) => sum + attempt.score);
    return total / attempts.length;
  }

  /// Confusion counts aggregated across attempts.
  Map<String, int> get weakCharacters {
    final totals = <String, int>{};
    for (final attempt in attempts) {
      for (final entry in attempt.confusion.entries) {
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
      }
    }
    return totals;
  }

  /// Returns a copy with the given changes.
  ProgressData copyWith({
    LearnerSettings? settings,
    List<PracticeAttempt>? attempts,
    SrsDeck? deck,
    KochState? koch,
    List<SavedMessage>? messages,
  }) {
    return ProgressData(
      settings: settings ?? this.settings,
      attempts: attempts ?? this.attempts,
      deck: deck ?? this.deck,
      koch: koch ?? this.koch,
      messages: messages ?? this.messages,
    );
  }
}

String _dayKey(DateTime time) {
  final local = time.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

Map<String, Object?> _cardToJson(SrsCard card) => {
  'character': card.character,
  'dueAt': card.dueAt.toUtc().toIso8601String(),
  'repetitions': card.repetitions,
  'intervalDays': card.intervalDays,
  'easeFactor': card.easeFactor,
  'lapses': card.lapses,
  'lastReviewedAt': card.lastReviewedAt?.toUtc().toIso8601String(),
};

SrsCard? _cardFromJson(Map<String, Object?> json) {
  final character = (json['character'] ?? '').toString();
  final dueAt = DateTime.tryParse((json['dueAt'] ?? '').toString());
  if (character.isEmpty || dueAt == null) return null;
  final last = DateTime.tryParse((json['lastReviewedAt'] ?? '').toString());
  return SrsCard(
    character: character,
    dueAt: dueAt,
    repetitions: _int(json['repetitions']),
    intervalDays: _int(json['intervalDays']),
    easeFactor: _double(
      json['easeFactor'],
      fallback: 2.5,
    ).clamp(1.3, 3.0).toDouble(),
    lapses: _int(json['lapses']),
    lastReviewedAt: last,
  );
}

KochState _kochFromJson(Map<String, Object?> json) {
  final unlocked = _int(
    json['unlockedCount'],
    fallback: 2,
  ).clamp(2, kochOrder.length).toInt();
  final wpm = _double(json['wpm'], fallback: 20).clamp(10.0, 40.0).toDouble();
  final streak = _int(json['highAccuracyStreak']).clamp(0, 999).toInt();
  return KochState(
    unlockedCount: unlocked,
    wpm: wpm,
    highAccuracyStreak: streak,
  );
}

MessageKind _messageKind(Object? value) => switch (value?.toString()) {
  'digits' => MessageKind.digits,
  'mixed' => MessageKind.mixed,
  'punctuation' => MessageKind.punctuation,
  'full' => MessageKind.full,
  'custom' => MessageKind.custom,
  _ => MessageKind.letters,
};

Set<String> _slowSymbols(Object? value) {
  if (value is! List) return const {'=', '+'};
  final result = <String>{};
  for (final item in value) {
    final symbol = normalizeCustomSymbol(item.toString());
    if (symbol != null) result.add(symbol);
  }
  return result;
}

Map<String, Object?> _map(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return {
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };
  }
  return const {};
}

List<Object?> _list(Object? value) => value is List ? value : const [];

int _int(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse('$value') ?? fallback;
}

double _double(Object? value, {double fallback = 0}) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? fallback;
}
