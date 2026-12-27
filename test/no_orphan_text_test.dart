// The test font draws every character, spaces included, as a square as wide as
// the font size. At size 10, a line of 200 px holds 20 characters.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_orphan_text/no_orphan_text.dart';

const _style = TextStyle(fontSize: 10, height: 1);

/// At 200 px, "eeee" is alone on the last line.
const _orphan = 'aaaa bbbb cccc dddd eeee';
const _orphanFixed = ['aaaa bbbb cccc', 'dddd eeee'];

Widget _frame(
  Widget child, {
  double width = 200,
  MediaQueryData media = const MediaQueryData(),
  TextDirection direction = TextDirection.ltr,
}) =>
    Directionality(
      textDirection: direction,
      child: MediaQuery(
        data: media,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    );

Text _text(
  String data, {
  TextAlign? align,
  int? maxLines,
  TextOverflow? overflow,
}) =>
    Text(
      data,
      style: _style,
      textAlign: align,
      maxLines: maxLines,
      overflow: overflow,
    );

RenderParagraph _paragraph(WidgetTester tester) =>
    tester.renderObject<RenderParagraph>(find.byType(RichText));

/// The painted lines, read from where each character was laid out.
List<String> _lines(WidgetTester tester) {
  final paragraph = _paragraph(tester);
  final text = paragraph.text.toPlainText();
  final lines = <String>[];
  double? top;
  for (var i = 0; i < text.length; i++) {
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (boxes.isNotEmpty && boxes.first.top != top) {
      top = boxes.first.top;
      lines.add('');
    }
    lines.last += text[i];
  }
  return [for (final line in lines) line.trim()];
}

/// Lays out [text] alone and then wrapped, checks that the size and the line
/// count are the same, and returns both sets of lines.
Future<({List<String> plain, List<String> fixed})> _compare(
  WidgetTester tester,
  Text text, {
  KeepTogether? keepTogether,
  double width = 200,
  MediaQueryData media = const MediaQueryData(),
  TextDirection direction = TextDirection.ltr,
}) async {
  await tester.pumpWidget(
    _frame(text, width: width, media: media, direction: direction),
  );
  final plainSize = tester.getSize(find.byType(Text));
  final plain = _lines(tester);
  await tester.pumpWidget(
    _frame(
      NoOrphanText(keepTogether: keepTogether, child: text),
      width: width,
      media: media,
      direction: direction,
    ),
  );
  expect(tester.takeException(), isNull);
  expect(tester.getSize(find.byType(NoOrphanText)), plainSize);
  final fixed = _lines(tester);
  expect(fixed.length, plain.length);
  return (plain: plain, fixed: fixed);
}

Future<void> _expectUntouched(
  WidgetTester tester,
  Text text, {
  KeepTogether? keepTogether,
  double width = 200,
}) async {
  final result = await _compare(
    tester,
    text,
    keepTogether: keepTogether,
    width: width,
  );
  expect(result.fixed, result.plain);
}

bool _numberAndNext(String word, String nextWord) => int.tryParse(word) != null;

bool _chapterNumber(String word, String nextWord) =>
    word == 'chapter' && int.tryParse(nextWord) != null;

void main() {
  group('orphans', () {
    testWidgets('brings a word down to the last line', (tester) async {
      final result = await _compare(tester, _text(_orphan));
      expect(result.plain, ['aaaa bbbb cccc dddd', 'eeee']);
      expect(result.fixed, _orphanFixed);
    });

    testWidgets('fixes a text that fits in its maxLines', (tester) async {
      final result = await _compare(tester, _text(_orphan, maxLines: 2));
      expect(result.fixed, _orphanFixed);
    });

    testWidgets('covers Text.rich', (tester) async {
      const text = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'aaaa',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(text: ' bbbb cccc dddd eeee'),
          ],
        ),
        style: _style,
      );
      final result = await _compare(tester, text);
      expect(result.fixed, _orphanFixed);
    });

    testWidgets('uses the ambient DefaultTextStyle', (tester) async {
      await tester.pumpWidget(
        _frame(
          const DefaultTextStyle(
            style: _style,
            child: NoOrphanText(child: Text(_orphan)),
          ),
        ),
      );
      expect(_lines(tester), _orphanFixed);
    });
  });

  group('leaves the text alone when', () {
    testWidgets('it already ends well', (tester) async {
      await _expectUntouched(tester, _text('aaaa bbbb cccc dddd eeee ffff'));
    });

    testWidgets('no width fixes it', (tester) async {
      await _expectUntouched(tester, _text('aa bbbbbbbbbbbbbbbbbb cc'));
    });

    testWidgets('it fits on one line', (tester) async {
      await _expectUntouched(tester, _text('aaaa bbbb'));
    });

    testWidgets('it has one or two words', (tester) async {
      await _expectUntouched(tester, _text('aaaaaaaaaaaaaaa bbbbbbbbbbbbbbb'));
      await _expectUntouched(tester, _text('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'));
    });

    testWidgets('it is empty or only spaces', (tester) async {
      for (final data in ['', '   ']) {
        await tester.pumpWidget(_frame(NoOrphanText(child: _text(data))));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('it holds a line break', (tester) async {
      await _expectUntouched(tester, _text('aaaa\nbbbb cccc dddd eeee ffff'));
    });

    testWidgets('it is cut by maxLines', (tester) async {
      final text = _text(
        'aaaa bbbb cccc dddd eeee ffff gggg hhhh iiii jjjj',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
      await tester.pumpWidget(_frame(text));
      final plain = tester.getSize(find.byType(Text));
      await tester.pumpWidget(_frame(NoOrphanText(child: text)));
      expect(_paragraph(tester).didExceedMaxLines, isTrue);
      expect(_paragraph(tester).size, plain);
    });

    testWidgets('it does not wrap', (tester) async {
      const text = Text(_orphan, style: _style, softWrap: false);
      await tester.pumpWidget(_frame(const NoOrphanText(child: text)));
      expect(tester.takeException(), isNull);
      expect(_paragraph(tester).size, const Size(200, 10));
    });

    testWidgets('it is justified', (tester) async {
      await _expectUntouched(
        tester,
        _text(_orphan, align: TextAlign.justify),
      );
    });

    testWidgets('it holds an inline widget', (tester) async {
      const text = Text.rich(
        TextSpan(
          children: [
            WidgetSpan(child: SizedBox(width: 10, height: 10)),
            TextSpan(text: ' aaaa bbbb cccc ddd eeee'),
          ],
        ),
        style: _style,
      );
      await tester.pumpWidget(_frame(text));
      final plain = tester.renderObject<RenderBox>(find.byType(Text)).size;
      await tester.pumpWidget(_frame(const NoOrphanText(child: text)));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(NoOrphanText)), plain);
      expect(tester.getSize(find.byType(Text)), plain);
    });

    testWidgets('its width is unbounded', (tester) async {
      await tester.pumpWidget(
        _frame(Row(children: [NoOrphanText(child: _text('aaaa bbbb cccc'))])),
      );
      expect(tester.takeException(), isNull);
      expect(_lines(tester), ['aaaa bbbb cccc']);
    });
  });

  group('languages', () {
    testWidgets('Chinese, Japanese and Thai are left alone', (tester) async {
      for (final data in [
        '请在开放前三十分钟到达入口处等候谢谢大家',
        '開場の三十分前までに入口へお越しください',
        'Wi-Fi は 三階の受付カウンターでご利用いただけます',
        'กรุณามาถึงก่อนเวลาเปิด สามสิบนาที ที่ประตูทางเข้าหลัก',
      ]) {
        for (var width = 60.0; width <= 240; width += 20) {
          await _expectUntouched(tester, _text(data), width: width);
        }
      }
    });

    testWidgets('right-to-left text is fixed and stays on the right', (
      tester,
    ) async {
      const text = Text('אאאא בבבב גגגג דדדד הההה', style: _style);
      final result = await _compare(
        tester,
        text,
        direction: TextDirection.rtl,
      );
      expect(result.plain.last, 'הההה');
      expect(result.fixed.last, 'דדדד הההה');
      expect(tester.getTopRight(find.byType(RichText)).dx, 200);
      const end = Text(
        'אאאא בבבב גגגג דדדד הההה',
        style: _style,
        textAlign: TextAlign.end,
      );
      await _compare(tester, end, direction: TextDirection.rtl);
      expect(tester.getTopLeft(find.byType(RichText)).dx, 0);
    });
  });

  group('keepTogether', () {
    testWidgets('moves the first word down to the second', (tester) async {
      final result = await _compare(
        tester,
        _text('aaaa bbbb ccccccc 12 dddd eeee'),
        keepTogether: _numberAndNext,
      );
      expect(result.plain, ['aaaa bbbb ccccccc 12', 'dddd eeee']);
      expect(result.fixed, ['aaaa bbbb ccccccc', '12 dddd eeee']);
    });

    testWidgets('keeps a word with the number after it', (tester) async {
      final result = await _compare(
        tester,
        _text('aaaa bbbb cc chapter 4 dddd eeee'),
        keepTogether: _chapterNumber,
      );
      expect(result.plain, ['aaaa bbbb cc chapter', '4 dddd eeee']);
      expect(result.fixed, ['aaaa bbbb cc', 'chapter 4 dddd eeee']);
    });

    testWidgets('without it, only orphans are fixed', (tester) async {
      await _expectUntouched(tester, _text('aaaa bbbb ccccccc 12 dddd eeee'));
    });

    testWidgets('fixing an orphan never splits a pair', (tester) async {
      // The only fix for the orphan would leave "12" at the end of a line.
      const data = 'aaaa 12 dddddddddddd eeee';
      final without = await _compare(tester, _text(data));
      expect(without.fixed, ['aaaa 12', 'dddddddddddd eeee']);
      final result = await _compare(
        tester,
        _text(data),
        keepTogether: _numberAndNext,
      );
      expect(result.fixed, result.plain);
    });

    testWidgets('tries narrower widths until one has no split pair', (
      tester,
    ) async {
      // The first one leaves "12" at the end of a line.
      final result = await _compare(
        tester,
        _text('aaaa bbbbbbbb 12 ccc ee'),
        keepTogether: _numberAndNext,
      );
      expect(result.plain, ['aaaa bbbbbbbb 12 ccc', 'ee']);
      expect(result.fixed, ['aaaa bbbbbbbb', '12 ccc ee']);
    });

    testWidgets('fixing a pair does not split the last two words', (
      tester,
    ) async {
      // "24 cccc-" fits on a line, and "dddd" goes after the hyphen.
      await _expectUntouched(
        tester,
        _text('aaaaaaaaaaaaaaaa 28 November 24 cccc-dddd'),
        keepTogether: _numberAndNext,
      );
    });

    testWidgets('lays out again when the function changes', (tester) async {
      final text = _text('aaaa bbbb ccccccc 12 dddd eeee');
      await tester.pumpWidget(_frame(NoOrphanText(child: text)));
      expect(_lines(tester).last, 'dddd eeee');
      await tester.pumpWidget(
        _frame(NoOrphanText(keepTogether: _numberAndNext, child: text)),
      );
      expect(_lines(tester).last, '12 dddd eeee');
      await tester.pumpWidget(_frame(NoOrphanText(child: text)));
      expect(_lines(tester).last, 'dddd eeee');
    });
  });

  group('alignment', () {
    for (final (align, left) in [
      (TextAlign.left, 0.0),
      (TextAlign.start, 0.0),
      (TextAlign.center, 30.0),
      (TextAlign.end, 60.0),
      (TextAlign.right, 60.0),
    ]) {
      testWidgets('${align.name} is the same as with Text', (tester) async {
        final result = await _compare(tester, _text(_orphan, align: align));
        expect(result.fixed, _orphanFixed);
        // The longest line, 140 px, within the 200 px of the widget.
        final paragraph = _paragraph(tester);
        final box = paragraph.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 14),
        );
        final x = paragraph.localToGlobal(Offset(box.first.left, 0)).dx;
        expect(x, moreOrLessEquals(left, epsilon: 0.1));
      });
    }
  });

  group('accessibility', () {
    testWidgets('follows the text size of the system', (tester) async {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (var width = 120.0; width <= 360; width += 20) {
          await _compare(
            tester,
            _text('aaaa bbb ccccc dd eeee fff ggggg hh iiii'),
            width: width,
            media: MediaQueryData(textScaler: TextScaler.linear(scale)),
          );
        }
      }
      final result = await _compare(
        tester,
        _text(_orphan),
        width: 400,
        media: const MediaQueryData(textScaler: TextScaler.linear(2)),
      );
      expect(result.fixed, _orphanFixed);
    });

    testWidgets('does not change the string or the semantics', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_frame(NoOrphanText(child: _text(_orphan))));
      expect(_lines(tester), _orphanFixed);
      expect(find.text(_orphan), findsOneWidget);
      expect(find.bySemanticsLabel(_orphan), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('works with a semantics label', (tester) async {
      await tester.pumpWidget(
        _frame(
          const NoOrphanText(
            child: Text(_orphan, style: _style, semanticsLabel: 'label'),
          ),
        ),
      );
      expect(_lines(tester), _orphanFixed);
    });

    testWidgets('works when the text can be selected', (tester) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      final entry = OverlayEntry(
        builder: (context) => _frame(
          SelectableRegion(
            focusNode: focusNode,
            selectionControls: emptyTextSelectionControls,
            child: NoOrphanText(child: _text(_orphan)),
          ),
        ),
      );
      addTearDown(entry.dispose);
      addTearDown(entry.remove);
      await tester.pumpWidget(_frame(Overlay(initialEntries: [entry])));
      expect(tester.takeException(), isNull);
      expect(_paragraph(tester).registrar, isNotNull);
      expect(_lines(tester), _orphanFixed);
    });
  });

  group('layout', () {
    testWidgets('keeps the width of the longest line of the plain text', (
      tester,
    ) async {
      const text = Text(
        _orphan,
        style: _style,
        textWidthBasis: TextWidthBasis.longestLine,
      );
      Widget loose(Widget child) => _frame(
            Align(alignment: Alignment.topLeft, child: child),
          );
      await tester.pumpWidget(loose(text));
      final plain = tester.getSize(find.byType(Text));
      await tester.pumpWidget(loose(const NoOrphanText(child: text)));
      expect(_lines(tester), _orphanFixed);
      expect(tester.getSize(find.byType(NoOrphanText)), plain);
    });

    testWidgets('a text with a minimum height keeps its height', (
      tester,
    ) async {
      await tester.pumpWidget(
        _frame(
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 100),
            child: NoOrphanText(child: _text(_orphan)),
          ),
        ),
      );
      expect(_lines(tester), _orphanFixed);
      expect(tester.getSize(find.byType(RichText)).height, 100);
    });

    testWidgets('works inside IntrinsicHeight', (tester) async {
      Widget row(Widget child) => _frame(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [Expanded(child: child)],
              ),
            ),
          );
      await tester.pumpWidget(row(_text(_orphan)));
      final plain = tester.getSize(find.byType(IntrinsicHeight));
      await tester.pumpWidget(row(NoOrphanText(child: _text(_orphan))));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(IntrinsicHeight)), plain);
      expect(_lines(tester), _orphanFixed);
    });

    testWidgets('takes taps in the whole widget, like Text', (tester) async {
      for (final (data, height) in [(_orphan, null), ('aaaa', 100.0)]) {
        var taps = 0;
        await tester.pumpWidget(
          _frame(
            SizedBox(
              height: height,
              child: GestureDetector(
                onTap: () => taps++,
                child: NoOrphanText(child: _text(data)),
              ),
            ),
          ),
        );
        final rect = tester.getRect(find.byType(NoOrphanText));
        await tester.tapAt(rect.bottomRight - const Offset(1, 1));
        expect(taps, 1);
      }
    });

    testWidgets('dry layout, intrinsic sizes and baseline are the same', (
      tester,
    ) async {
      const limits = BoxConstraints(maxWidth: 200);
      List<Object?> measure(RenderBox box) => [
            box.getDryLayout(limits),
            box.getDryBaseline(limits, TextBaseline.alphabetic),
            box.getMinIntrinsicWidth(double.infinity),
            box.getMaxIntrinsicWidth(double.infinity),
            box.getMinIntrinsicHeight(200),
            box.getMaxIntrinsicHeight(200),
          ];
      await tester.pumpWidget(_frame(_text(_orphan)));
      final plain = measure(tester.renderObject(find.byType(Text)));
      await tester.pumpWidget(_frame(NoOrphanText(child: _text(_orphan))));
      expect(measure(tester.renderObject(find.byType(NoOrphanText))), plain);
    });

    testWidgets('lays out again when anything changes', (tester) async {
      Future<List<String>> pump(
        String data, {
        double width = 200,
        double scale = 1,
        TextStyle style = _style,
      }) async {
        await tester.pumpWidget(
          _frame(
            NoOrphanText(child: Text(data, style: style)),
            width: width,
            media: MediaQueryData(textScaler: TextScaler.linear(scale)),
          ),
        );
        return _lines(tester);
      }

      expect(await pump(_orphan), _orphanFixed);
      // Text.
      expect(await pump('$_orphan ffff'), [
        'aaaa bbbb cccc dddd',
        'eeee ffff',
      ]);
      expect(await pump(_orphan), _orphanFixed);
      // Width.
      expect(await pump(_orphan, width: 240), [_orphan]);
      expect(await pump(_orphan), _orphanFixed);
      // Text size.
      expect(await pump(_orphan, scale: 0.5), [_orphan]);
      expect(tester.getSize(find.byType(NoOrphanText)), const Size(200, 5));
      expect(await pump(_orphan), _orphanFixed);
      // Style.
      expect(
        await pump(_orphan, style: _style.copyWith(fontSize: 8)),
        [_orphan],
      );
      expect(await pump(_orphan), _orphanFixed);
      // A color changes no measure.
      expect(
        await pump(_orphan,
            style: _style.copyWith(color: const Color(0xFFFF0000))),
        _orphanFixed,
      );
    });

    testWidgets('measures again when a font loads late', (tester) async {
      const style = TextStyle(fontFamily: 'Late', fontSize: 10, height: 1);
      const text = Text(_orphan, style: style);
      // Until the font loads, the test font takes its place.
      await tester.pumpWidget(_frame(const NoOrphanText(child: text)));
      expect(_lines(tester), _orphanFixed);
      // Roboto comes with the SDK. It is narrower: everything fits on a line.
      final root = Platform.environment['FLUTTER_ROOT']!;
      final file = File(
        '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      );
      final bytes = ByteData.sublistView(file.readAsBytesSync());
      await tester.runAsync(
        (FontLoader('Late')..addFont(Future.value(bytes))).load,
      );
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/system',
        utf8.encode(jsonEncode({'type': 'fontsChange'})).buffer.asByteData(),
        (_) {},
      );
      await tester.pump();
      expect(_lines(tester), [_orphan]);
      expect(tester.getSize(find.byType(NoOrphanText)), const Size(200, 10));
      // The web can't read the font from a file.
    }, skip: kIsWeb);
  });

  group('updates', () {
    const big = TextStyle(fontSize: 20, height: 1);

    double firstGlyph(WidgetTester tester) {
      final paragraph = _paragraph(tester);
      final box = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
      return paragraph.localToGlobal(Offset(box.first.left, 0)).dx;
    }

    testWidgets('a new text is fixed under tight constraints', (tester) async {
      Widget tight(String data) => _frame(
            SizedBox(height: 100, child: NoOrphanText(child: _text(data))),
          );
      await tester.pumpWidget(tight('loading'));
      await tester.pumpWidget(tight(_orphan));
      expect(_lines(tester), _orphanFixed);
      expect(tester.getSize(find.byType(NoOrphanText)), const Size(200, 100));
      await tester.pumpWidget(tight('loading'));
      expect(_lines(tester), ['loading']);
      expect(tester.getSize(find.byType(NoOrphanText)), const Size(200, 100));
    });

    for (final (from, to, x) in [
      (TextAlign.left, TextAlign.right, 60.0),
      (TextAlign.right, TextAlign.left, 0.0),
      (TextAlign.left, TextAlign.center, 30.0),
    ]) {
      testWidgets('${from.name} to ${to.name} moves the text', (tester) async {
        await tester.pumpWidget(
          _frame(NoOrphanText(child: _text(_orphan, align: from))),
        );
        await tester.pumpWidget(
          _frame(NoOrphanText(child: _text(_orphan, align: to))),
        );
        expect(firstGlyph(tester), moreOrLessEquals(x, epsilon: 0.1));
        expect(_lines(tester), _orphanFixed);
      });
    }

    testWidgets('follows the alignment of DefaultTextStyle', (tester) async {
      const child = NoOrphanText(child: Text(_orphan));
      Widget aligned(TextAlign align) => _frame(
            DefaultTextStyle(style: _style, textAlign: align, child: child),
          );
      await tester.pumpWidget(aligned(TextAlign.left));
      await tester.pumpWidget(aligned(TextAlign.right));
      expect(firstGlyph(tester), moreOrLessEquals(60, epsilon: 0.1));
    });

    testWidgets('a new alignment works on a text with no fix', (tester) async {
      for (final data in ['aaaa', 'aaaa bbbb cccc dddd eeee ffff']) {
        for (final label in [null, 'label']) {
          await tester.pumpWidget(const SizedBox());
          for (final align in [TextAlign.left, TextAlign.center]) {
            await tester.pumpWidget(
              _frame(
                NoOrphanText(
                  child: Text(
                    data,
                    style: _style,
                    textAlign: align,
                    semanticsLabel: label,
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
          }
        }
      }
    });

    testWidgets('the child can change its structure', (tester) async {
      for (final label in [null, 'label', null]) {
        await tester.pumpWidget(
          _frame(
            NoOrphanText(
              child: Text(_orphan, style: _style, semanticsLabel: label),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(_lines(tester), _orphanFixed);
      }
    });

    testWidgets('works with no height', (tester) async {
      for (final (data, align) in [
        (_orphan, TextAlign.left),
        ('aaaa bbbb', TextAlign.right),
        (_orphan, TextAlign.center),
      ]) {
        await tester.pumpWidget(
          _frame(
            SizedBox(
              height: 0,
              child: NoOrphanText(
                child: Text(
                  data,
                  style: _style,
                  textAlign: align,
                  semanticsLabel: 'label',
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(NoOrphanText)), const Size(200, 0));
      }
    });

    testWidgets('left to justify stops fixing', (tester) async {
      for (final align in [TextAlign.left, TextAlign.justify]) {
        await tester.pumpWidget(
          _frame(NoOrphanText(child: _text(_orphan, align: align))),
        );
      }
      expect(_lines(tester), ['aaaa bbbb cccc dddd', 'eeee']);
    });

    testWidgets('overflow changes the lines', (tester) async {
      Widget overflow(TextOverflow value) =>
          _frame(NoOrphanText(child: _text(_orphan, overflow: value)));
      Size size() => tester.getSize(find.byType(NoOrphanText));
      await tester.pumpWidget(overflow(TextOverflow.clip));
      expect(size(), const Size(200, 20));
      await tester.pumpWidget(overflow(TextOverflow.ellipsis));
      expect(size(), const Size(200, 10));
      await tester.pumpWidget(overflow(TextOverflow.clip));
      expect(_lines(tester), _orphanFixed);
    });

    testWidgets('a hot reload reads keepTogether again', (tester) async {
      var together = false;
      bool rule(String word, String nextWord) => together && word == '12';
      await tester.pumpWidget(
        _frame(
          NoOrphanText(
            keepTogether: rule,
            child: _text('aaaa bbbb ccccccc 12 dddd eeee'),
          ),
        ),
      );
      expect(_lines(tester).last, 'dddd eeee');
      together = true;
      tester.renderObject(find.byType(NoOrphanText)).reassemble();
      await tester.pump();
      expect(_lines(tester).last, '12 dddd eeee');
    });

    testWidgets('mixed font sizes keep the number of lines', (tester) async {
      const text = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: 'aaaa', style: big),
            TextSpan(text: ' aaaaaaaa aaaaaaaa aaaaaaaa'),
            TextSpan(text: ' aa', style: big),
          ],
        ),
        style: _style,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      );
      await tester.pumpWidget(
        _frame(const NoOrphanText(child: text), width: 220),
      );
      expect(_paragraph(tester).didExceedMaxLines, isFalse);
    });

    testWidgets('mixed font sizes keep the first baseline', (tester) async {
      const text = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: 'aaaa bbbb cccc '),
            TextSpan(text: 'DD', style: big),
            TextSpan(text: ' eeee'),
          ],
        ),
        style: _style,
      );
      double labelTop() => tester.getTopLeft(find.text('label')).dy;
      Widget row(Widget child) => _frame(
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: child),
                const SizedBox(
                  width: 50,
                  child: Text('label', style: _style),
                ),
              ],
            ),
            width: 250,
          );
      await tester.pumpWidget(row(text));
      final plain = labelTop();
      await tester.pumpWidget(row(const NoOrphanText(child: text)));
      expect(labelTop(), plain);
    });
  });

  group('words', () {
    testWidgets('are never broken by the fix', (tester) async {
      await _expectUntouched(tester, _text('aaaa 한국어를공부 and'), width: 110);
      await _expectUntouched(
        tester,
        _text('see example.com/page now'),
        width: 200,
      );
    });

    testWidgets('a pair is fixed even when the orphan has no fix', (
      tester,
    ) async {
      final result = await _compare(
        tester,
        _text('aaaa bbbb ccccccc 12 dddd eeeeeeeeeeeeeeeeee'),
        keepTogether: _numberAndNext,
      );
      expect(result.plain.first, 'aaaa bbbb ccccccc 12');
      expect(result.fixed, [
        'aaaa bbbb ccccccc',
        '12 dddd',
        'eeeeeeeeeeeeeeeeee',
      ]);
    });

    testWidgets('the orphan is fixed even when a pair has no fix', (
      tester,
    ) async {
      final result = await _compare(
        tester,
        _text('aaaa 12 bbbbbbbbbbbbbbbbbb cccc dddd eeee ffff gggg'),
        keepTogether: _numberAndNext,
      );
      expect(result.plain.last, 'gggg');
      expect(result.fixed, [
        'aaaa 12',
        'bbbbbbbbbbbbbbbbbb',
        'cccc dddd eeee',
        'ffff gggg',
      ]);
    });

    testWidgets('a last word without spaces of its own is not an orphan', (
      tester,
    ) async {
      await _expectUntouched(tester, _text('aaaa bbbb cccc dddd 受付'));
    });

    testWidgets('a text of more than 100 lines is left alone', (tester) async {
      String lines(int count) => 'aaaaaaaaaaaaaaaaa ' * (count - 2) + _orphan;
      final short = await _compare(tester, _text(lines(100)));
      expect(short.fixed.last, 'dddd eeee');
      await _expectUntouched(tester, _text(lines(101)));
    });
  });

  group('details', () {
    testWidgets('semantics labels of spans do not move the offsets',
        (tester) async {
      const text = Text.rich(
        TextSpan(
          children: [
            TextSpan(
                text: 'aaaa',
                semanticsLabel: 'a much longer label than the text'),
            TextSpan(text: ' bbbb cccc dddd eeee'),
          ],
        ),
        style: _style,
      );
      await tester.pumpWidget(_frame(const NoOrphanText(child: text)));
      // "dddd eeee" goes down: the paragraph is narrower than the widget.
      expect(_paragraph(tester).constraints.maxWidth, lessThan(200));
    });

    testWidgets('a new text reads its words again', (tester) async {
      Widget app(String data) => _frame(
            NoOrphanText(keepTogether: _numberAndNext, child: _text(data)),
            width: 90,
          );
      await tester.pumpWidget(app('hhhhhhhh iiiiiiiiiiii 33 eeeee'));
      await tester.pumpWidget(app('eeeee bb a'));
      expect(_paragraph(tester).constraints.maxWidth, lessThan(90));
    });

    testWidgets('a truncated text is not rearranged', (tester) async {
      await _expectUntouched(
        tester,
        _text('3 12 aa 12 eeeee hhhhhhhh ffffff hhhhhhhh eeeee', maxLines: 2),
        keepTogether: _numberAndNext,
        width: 100,
      );
    });

    testWidgets('a pair with the last word of a script without spaces is kept',
        (tester) async {
      final result = await _compare(
        tester,
        _text('hhhhhhhh ffffff ggggggg 12 受付'),
        keepTogether: _numberAndNext,
        width: 100,
      );
      expect(result.fixed.last, '12 受付');
    });

    testWidgets('never goes below 60% of the width', (tester) async {
      await _expectUntouched(
        tester,
        _text('3 eeeee bb cc a iiiiiiiiiiii'),
        keepTogether: _numberAndNext,
        width: 270,
      );
    });

    testWidgets('keeps the height with mixed font sizes', (tester) async {
      const text = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: 'iiiiiiiiiii'),
            TextSpan(text: 'i c', style: TextStyle(fontSize: 20)),
            TextSpan(text: 'cc 한국'),
          ],
        ),
        style: _style,
      );
      await tester.pumpWidget(_frame(text, width: 210));
      final plain = _paragraph(tester).size;
      await tester
          .pumpWidget(_frame(const NoOrphanText(child: text), width: 210));
      expect(_paragraph(tester).size.height, plain.height);
    });

    testWidgets('a no-break space does not make two words', (tester) async {
      final result =
          await _compare(tester, _text('aaaa bbbb cccc dddd eeee\u00a0?'));
      expect(result.fixed.last, 'dddd eeee\u00a0?');
    });

    testWidgets('a justified text with a pair to keep is left alone',
        (tester) async {
      await _expectUntouched(
        tester,
        _text('dddd 受付 ggggggg eeeee bb iiiiiiiiiiii 3 ggggggg 受付',
            align: TextAlign.justify),
        keepTogether: _numberAndNext,
        width: 140,
      );
    });
  });
}
