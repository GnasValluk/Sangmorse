/// Speed helpers shared by the training, self-test and exam screens.
library;

/// Number of Morse characters in one standard PARIS word.
const int morseCharactersPerWord = 5;

/// Characters (letters, digits and punctuation) sent per minute at [wpm].
int charactersPerMinute(double wpm) => (wpm * morseCharactersPerWord).round();

/// Vietnamese speed label, e.g. `20 WPM · 100 chữ/phút`.
String formatSpeed(double wpm) =>
    '${wpm.round()} WPM · ${charactersPerMinute(wpm)} chữ/phút';

/// Short characters-per-minute label, e.g. `100 chữ/phút`.
String formatCharactersPerMinute(double wpm) =>
    '${charactersPerMinute(wpm)} chữ/phút';
