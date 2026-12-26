# no_orphan_text

Keeps a multi-line `Text` from ending with a single word on its last line.

![The same text with Text, ending in one word, and with NoOrphanText, ending in two](doc/before_after.png)

- **Same size.** The widget takes the space the `Text` would take, with the same
  number of lines. Nothing around it moves.
- **Same string.** No line breaks or special spaces are added. `find.text` and
  screen readers see your text.
- **Only fixes what is wrong.** A text that already ends well is not touched.
- **Follows the text size of the system**, and other accessibility settings.
- **Works inside `IntrinsicHeight`**, because it does not use `LayoutBuilder`.

## Usage

Wrap the `Text`:

```dart
import 'package:no_orphan_text/no_orphan_text.dart';

NoOrphanText(
  child: Text('Your table is ready and the kitchen closes at midnight'),
)
```

It also takes a `Text.rich`.

## Keep two words together

`keepTogether` tells which two words should stay on the same line. For example,
a day and its month:

```dart
const months = {'November', 'December'};

bool dayAndMonth(String word, String nextWord) =>
    int.tryParse(word) != null && months.contains(nextWord);

NoOrphanText(
  keepTogether: dayAndMonth,
  child: Text('The street market runs from 28 November to 4 December'),
)
```

Pass a top-level or static function. A closure created in `build` is a new
object each time, and makes the text lay out again.

The package has no word lists and knows no language: which words go together is
up to you.

## Limitations

The text is laid out a little narrower, so some texts have no fix. They stay as
a plain `Text` would show them. The text is also left alone when it:

- fits on one line, or is cut by `maxLines`;
- does not wrap, or has a line break (`\n`);
- has an inline widget (`WidgetSpan`);
- is justified;
- ends in a script written without spaces, such as Chinese, Japanese or Thai.

Right-to-left text works.

To make all the lines about the same length, which this package does not do,
look for a text balancing package.

## Cost

A text that needs no fix is laid out once, like a `Text`, and then its lines are
checked. Only a text that needs a fix is measured again, up to nine times. The
result is kept until the text or its constraints change.

Layout of 100 texts, in milliseconds. This is debug mode on a computer, so
compare the columns with each other:

| Case | Layout | Text (ms) | NoOrphanText (ms) |
|---|---|---|---|
| one line | first | 2.95 | 4.42 |
| one line | new width | 0.73 | 1.62 |
| wraps, already ends well | first | 1.66 | 3.02 |
| wraps, already ends well | new width | 0.68 | 1.18 |
| orphan, fixed | first | 1.47 | 2.44 |
| orphan, fixed | new width | 0.73 | 1.08 |
| orphan, no fix | first | 1.53 | 6.00 |
| orphan, no fix | new width | 0.73 | 4.76 |

Run it with `flutter test benchmark/layout_benchmark.dart` in the repository.
