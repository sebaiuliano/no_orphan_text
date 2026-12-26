// Layout time of 100 texts, with Text and with NoOrphanText.
//
// Run: flutter test benchmark/layout_benchmark.dart
//
// Tests run in debug mode: compare the two columns, not the absolute times.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_orphan_text/no_orphan_text.dart';

const _width = 320.0;
const _count = 100;
const _warmUp = 5;
const _repetitions = 21;
const _style = TextStyle(fontFamily: 'Roboto', fontSize: 16);

const _cases = {
  'one line': [
    'Open every day',
    'Free entry on Sundays',
    'Bring your own cup',
  ],
  'wraps, already ends well': [
    'Bring a light jacket because the evenings by the lake can get cold',
    'We could not save your changes, so check your connection and try again',
    'The library keeps your book for three days and then puts it back',
  ],
  'orphan, fixed': [
    'Your table is ready now and the kitchen closes tonight',
    'Please arrive at least thirty minutes before the first opening',
    'Leave your bike at the back gate and take the stairs up',
  ],
  'orphan, no fix': [
    'Go to extraordinarilylongname.example.com now',
    'See averyveryverylongaddress.example.com/page today',
  ],
};

Widget _list(List<String> texts, double width, {required bool wrapped}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            maxHeight: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _count; i++)
                  if (wrapped)
                    NoOrphanText(
                      child: Text(texts[i % texts.length], style: _style),
                    )
                  else
                    Text(texts[i % texts.length], style: _style),
              ],
            ),
          ),
        ),
      ),
    );

double _median(List<double> values) {
  final sorted = [...values]..sort();
  return sorted[sorted.length ~/ 2];
}

void main() {
  testWidgets('layout', (tester) async {
    final root = Platform.environment['FLUTTER_ROOT']!;
    final font = File(
      '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
    ).readAsBytesSync();
    await tester.runAsync(
      (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(font))))
          .load,
    );

    double timeLayout() {
      final watch = Stopwatch()..start();
      tester.binding.rootPipelineOwner.flushLayout();
      return watch.elapsedMicroseconds / 1000;
    }

    final table = StringBuffer()
      ..writeln('| Case | Layout | Text (ms) | NoOrphanText (ms) |')
      ..writeln('|---|---|---|---|');
    for (final MapEntry(key: name, value: texts) in _cases.entries) {
      final first = {false: <double>[], true: <double>[]};
      final newWidth = {false: <double>[], true: <double>[]};
      for (var i = 0; i < _warmUp + _repetitions; i++) {
        // Alternates which one goes first.
        for (final wrapped in i.isEven ? [false, true] : [true, false]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            _list(texts, _width, wrapped: wrapped),
            phase: EnginePhase.build,
          );
          final a = timeLayout();
          await tester.pump();
          await tester.pumpWidget(
            _list(texts, _width - 0.5, wrapped: wrapped),
            phase: EnginePhase.build,
          );
          final b = timeLayout();
          await tester.pump();
          if (i < _warmUp) continue;
          first[wrapped]!.add(a);
          newWidth[wrapped]!.add(b);
        }
      }
      for (final (label, times) in [
        ('first', first),
        ('new width', newWidth),
      ]) {
        final plain = _median(times[false]!).toStringAsFixed(2);
        final fixed = _median(times[true]!).toStringAsFixed(2);
        table.writeln('| $name | $label | $plain | $fixed |');
      }
    }
    // ignore: avoid_print
    print(table);
  });
}
