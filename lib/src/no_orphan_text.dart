import 'dart:math' as math;
import 'dart:ui' as ui show BoxHeightStyle, LineMetrics;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Whether a line should not break between [word] and [nextWord].
///
/// Words are separated by whitespace and keep their punctuation, so the last
/// word of "Open daily." is `daily.`.
typedef KeepTogether = bool Function(String word, String nextWord);

/// Wraps a [Text] so that its last line does not hold a single word (an
/// orphan).
///
/// ```dart
/// NoOrphanText(
///   child: Text('Your table is ready and the kitchen closes at midnight'),
/// )
/// ```
///
/// The text is laid out a little narrower, just enough to bring one more word
/// down to the last line. To the widgets around it, nothing changes:
///
///  * the widget has the same size and the text has the same number of lines;
///  * the string is not changed, so finders and screen readers see the same
///    text;
///  * a text that already ends well is left alone.
///
/// The text is also left alone when no width fixes it, and when it:
///
///  * fits on one line, or is cut by its `maxLines`;
///  * does not soft-wrap, or holds a line break (`\n`);
///  * holds an inline widget ([WidgetSpan]);
///  * is justified ([TextAlign.justify]);
///  * has a word wider than the widget, or more than 100 lines.
///
/// A text that ends in a script written without spaces, such as Chinese,
/// Japanese or Thai, is not checked for orphans. Only [keepTogether] applies.
///
/// A word is never broken to fix the text, not even at a hyphen or a slash.
///
/// It works inside [IntrinsicHeight] and other widgets that ask for intrinsic
/// sizes, because it does not use a [LayoutBuilder].
final class NoOrphanText extends SingleChildRenderObjectWidget {
  /// Wraps [child], a [Text] or a [Text.rich].
  const NoOrphanText({super.key, this.keepTogether, required Text super.child});

  /// Tells which two words should stay on the same line, when possible.
  ///
  /// For example, to keep a day next to its month:
  ///
  /// ```dart
  /// const months = {'November', 'December'};
  ///
  /// bool dayAndMonth(String word, String nextWord) =>
  ///     int.tryParse(word) != null && months.contains(nextWord);
  ///
  /// NoOrphanText(
  ///   keepTogether: dayAndMonth,
  ///   child: Text('The street market runs from 28 November to 4 December'),
  /// )
  /// ```
  ///
  /// It is called with neighboring words of a text that wraps. It is not called
  /// with the last two when they already have to share a line to avoid an
  /// orphan. It must always return the same result for the same words. Prefer a
  /// top-level or static function: a closure created in a `build` method is a
  /// new object every time, and makes the text lay out again.
  ///
  /// Fixing an orphan never splits two words that the plain [Text] kept
  /// together.
  final KeepTogether? keepTogether;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNoOrphanText(keepTogether, _textAlign(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderNoOrphanText)
      ..keepTogether = keepTogether
      ..textAlign = _textAlign(context);
  }

  TextAlign? _textAlign(BuildContext context) =>
      (child! as Text).textAlign ?? DefaultTextStyle.of(context).textAlign;
}

/// Sizes itself like the plain text, lays the child out at the narrower width
/// that fixes its lines (if any) and shifts it to keep its alignment.
///
/// The child is laid out first at the full width. Its own paragraph tells
/// whether the lines need a fix, and only then a [TextPainter] is created for
/// the search. The result is kept until the text or the constraints change.
class _RenderNoOrphanText extends RenderShiftedBox
    with RelayoutWhenSystemFontsChangeMixin {
  _RenderNoOrphanText(this._keepTogether, this._textAlign) : super(null);

  /// The narrowest width tried, as a fraction of the available width.
  static const double _minWidthFactor = 0.6;

  /// The most line breaks tried. Each one is a layout.
  static const int _maxSteps = 8;

  /// The most lines a text can have to look for a fix. Reading where they end
  /// gets slow with many more.
  static const int _maxLines = 100;

  /// How much below the longest line the next width is tried: just enough to
  /// push its last word down.
  static const double _nudge = 0.01;

  static final RegExp _word = RegExp(r'\S+');
  static final RegExp _space = RegExp(r'\s');
  static final RegExp _hardBreak = RegExp('[\n\r\v\f\u0085\u2028\u2029]');

  /// Scripts that wrap inside what looks like one word, for lack of spaces.
  static final RegExp _unspacedScript = RegExp(
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Thai}'
    r'\p{Script=Lao}\p{Script=Khmer}\p{Script=Myanmar}]',
    unicode: true,
  );

  KeepTogether? get keepTogether => _keepTogether;
  KeepTogether? _keepTogether;
  set keepTogether(KeepTogether? value) {
    if (value == _keepTogether) return;
    _keepTogether = value;
    _inputs = null;
    markNeedsLayout();
  }

  /// The alignment of the child. A paragraph only paints again when it changes,
  /// but here it moves the child.
  TextAlign? get textAlign => _textAlign;
  TextAlign? _textAlign;
  set textAlign(TextAlign? value) {
    if (value == _textAlign) return;
    _textAlign = value;
    markNeedsLayout();
  }

  // What the last result was computed for.
  _Inputs? _inputs;
  BoxConstraints? _constraints;

  // The last result: the narrower width (null: the text stays as is) and the
  // size of the plain text.
  double? _fixedWidth;
  Size _plainSize = Size.zero;

  // The text and what to look for in it.
  String _plain = '';
  bool _eligible = false;
  // The width of the text when it fit on one line.
  double? _oneLineWidth;
  // The pairs of words that keepTogether wants on one line. Null until the
  // text wraps.
  List<_Pair>? _pairs;
  // The last two words, to avoid an orphan. Null when there is nothing to do.
  _Pair? _lastPair;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    // With a tight height, a new text would lay out the child alone and never
    // get here. The height is put back when setting the size.
    var childConstraints = constraints.copyWith(minHeight: 0);
    if (childConstraints.isTight) childConstraints = constraints.loosen();
    final paragraph = _paragraphOf(child);
    final inputs = paragraph == null ? null : _Inputs.of(paragraph);
    if (inputs == null || inputs != _inputs || constraints != _constraints) {
      // First as the plain text. Its lines tell whether it needs a fix.
      child.layout(childConstraints, parentUsesSize: true);
      // A copy, because in debug mode the size belongs to that child.
      _plainSize = Size.copy(constraints.constrain(child.size));
      _constraints = constraints;
      if (inputs != _inputs) _read(inputs);
      _fixedWidth = paragraph == null ? null : _widthFor(paragraph);
    }
    final width = _fixedWidth;
    child.layout(
      width == null
          ? childConstraints
          : BoxConstraints(maxWidth: width, maxHeight: constraints.maxHeight),
      parentUsesSize: true,
    );
    size = width == null ? constraints.constrain(child.size) : _plainSize;
    (child.parentData! as BoxParentData).offset = Offset(
      paragraph == null
          ? 0
          : _alignedOffset(size.width - child.size.width, paragraph),
      0,
    );
  }

  /// The child's paragraph: the child itself, or below the boxes that a [Text]
  /// adds for a semantics label or for selection.
  static RenderParagraph? _paragraphOf(RenderBox box) {
    RenderObject? node = box;
    while (node is RenderProxyBox) {
      node = node.child;
    }
    return node is RenderParagraph ? node : null;
  }

  static bool _hasPlaceholder(InlineSpan span) =>
      !span.visitChildren((child) => child is! PlaceholderSpan);

  void _read(_Inputs? inputs) {
    _inputs = inputs;
    _pairs = null;
    _oneLineWidth = null;
    _eligible = inputs != null &&
        inputs.softWrap &&
        inputs.maxLines != 1 &&
        inputs.textAlign != TextAlign.justify &&
        !_hasPlaceholder(inputs.text);
    if (!_eligible) return;
    _plain = inputs!.text.toPlainText(includeSemanticsLabels: false);
    _eligible = !_hardBreak.hasMatch(_plain);
  }

  /// The narrower width that fixes the lines of [paragraph], laid out as the
  /// plain text, or null when the text stays as is.
  double? _widthFor(RenderParagraph paragraph) {
    final maxWidth = constraints.maxWidth;
    if (!_eligible || !maxWidth.isFinite || maxWidth <= 0) return null;
    return _isClean(paragraph, maxWidth) ? null : _search(maxWidth);
  }

  /// Whether the lines of [paragraph] need no fix. Reads the paragraph as it
  /// was laid out, without measuring the text again.
  bool _isClean(RenderParagraph paragraph, double maxWidth) {
    // It fit on one line in less space (a pixel of slack for rounding).
    final oneLineWidth = _oneLineWidth;
    if (oneLineWidth != null && maxWidth >= oneLineWidth + 1) return true;
    // Reads the boxes before anything else: a new alignment drops the lines of
    // the paragraph, and this lays them out again.
    final boxes = _boxes(paragraph, 0, _plain.length);
    if (paragraph.didExceedMaxLines) return true;
    if (_shareLine(boxes)) {
      var left = double.infinity;
      var right = double.negativeInfinity;
      for (final box in boxes) {
        left = math.min(left, box.left);
        right = math.max(right, box.right);
      }
      if (boxes.isNotEmpty) _oneLineWidth = right - left;
      return true;
    }
    if (_pairs == null) _readPairs();
    bool shareLine(_Pair pair) =>
        _shareLine(_boxes(paragraph, pair.start, pair.end));
    final lastPair = _lastPair;
    return (lastPair == null || shareLine(lastPair)) &&
        _pairs!.every(shareLine);
  }

  static List<TextBox> _boxes(RenderParagraph paragraph, int start, int end) =>
      paragraph.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
        // With this height style, all the boxes of a line share their top.
        boxHeightStyle: ui.BoxHeightStyle.max,
      );

  static bool _shareLine(List<TextBox> boxes) {
    for (final box in boxes) {
      if (box.top != boxes.first.top) return false;
    }
    return true;
  }

  void _readPairs() {
    final words = _word.allMatches(_plain).toList();
    // Two words on two lines can't share the last one.
    final checksOrphan =
        words.length > 2 && !_unspacedScript.hasMatch(words.last.group(0)!);
    _Pair pairAt(int i) =>
        _Pair(words[i].start, words[i].end, words[i + 1].end);
    _lastPair = checksOrphan ? pairAt(words.length - 2) : null;
    final keepTogether = this.keepTogether;
    _pairs = [
      if (keepTogether != null && words.length > 2)
        for (var i = 0; i < words.length - (checksOrphan ? 2 : 1); i++)
          if (keepTogether(words[i].group(0)!, words[i + 1].group(0)!))
            pairAt(i),
    ];
  }

  double? _search(double maxWidth) {
    final inputs = _inputs!;
    final painter = TextPainter(
      text: inputs.text,
      textAlign: inputs.textAlign,
      textDirection: inputs.textDirection,
      textScaler: inputs.textScaler,
      locale: inputs.locale,
      strutStyle: inputs.strutStyle,
      textWidthBasis: inputs.textWidthBasis,
      textHeightBehavior: inputs.textHeightBehavior,
    );
    try {
      return _searchWith(painter, maxWidth);
    } finally {
      painter.dispose();
    }
  }

  double? _searchWith(TextPainter painter, double maxWidth) {
    painter.layout(maxWidth: maxWidth);
    final plainMetrics = painter.computeLineMetrics();
    if (plainMetrics.length > _maxLines) return null;
    final plain = _readLines(painter);
    if (plain.isClean) return null;
    final height = painter.height;
    // Never narrower than the longest word.
    final floor = math.max(
      maxWidth * _minWidthFactor,
      painter.minIntrinsicWidth,
    );
    double? bestWidth;
    var best = plain;
    var metrics = plainMetrics;
    var width = maxWidth;
    // Not a bisection, because a narrower width can bring back a bad break.
    // Every real line break is tried instead, widest first: just below the
    // longest line, its last word moves down and the next break shows up.
    for (var step = 0; step < _maxSteps; step++) {
      width = math.min(width, _longestLine(metrics)) - _nudge;
      if (width < floor) break;
      painter.layout(maxWidth: width);
      metrics = painter.computeLineMetrics();
      // A narrower width only ever adds lines.
      if (metrics.length > plainMetrics.length) break;
      // With mixed font sizes, moving a word can change how tall a line is.
      if (painter.height != height ||
          metrics.first.baseline != plainMetrics.first.baseline) {
        continue;
      }
      final lines = _readLines(painter);
      if (!lines.improves(plain)) continue;
      if (lines.isClean) return width;
      if (bestWidth == null || lines.isBetterThan(best)) {
        bestWidth = width;
        best = lines;
      }
    }
    return bestWidth;
  }

  static double _longestLine(List<ui.LineMetrics> lines) =>
      lines.fold(0, (longest, line) => math.max(longest, line.width));

  _Lines _readLines(TextPainter painter) {
    // Where each line but the last ends, without its trailing spaces.
    final ends = <int>{};
    final brokenWords = <int>{};
    var start = 0;
    var last = '';
    while (true) {
      while (start < _plain.length && _space.hasMatch(_plain[start])) {
        start++;
      }
      if (start >= _plain.length) break;
      final boundary = painter.getLineBoundary(TextPosition(offset: start));
      final end = math.max(boundary.end, start + 1);
      last = _plain.substring(start, end).trimRight();
      final lastEnd = start + last.length;
      ends.add(lastEnd);
      if (lastEnd < _plain.length && !_space.hasMatch(_plain[lastEnd])) {
        brokenWords.add(lastEnd);
      }
      start = end;
    }
    return _Lines(
      orphan: _lastPair != null && !last.contains(_space),
      splitPairs: {
        for (final pair in _pairs!)
          if (ends.contains(pair.firstEnd)) pair.start,
      },
      splitsLastPair: ends.contains(_lastPair?.firstEnd),
      brokenWords: brokenWords,
    );
  }

  double _alignedOffset(double free, RenderParagraph paragraph) {
    final ltr = paragraph.textDirection == TextDirection.ltr;
    return switch (paragraph.textAlign) {
      TextAlign.left => 0,
      TextAlign.right => free,
      TextAlign.center => free / 2,
      TextAlign.start || TextAlign.justify => ltr ? 0 : free,
      TextAlign.end => ltr ? free : 0,
    };
  }

  // Like a paragraph, takes the taps next to its lines too.
  @override
  bool hitTestSelf(Offset position) => true;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      child?.getDryLayout(constraints) ?? constraints.smallest;

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) =>
      child?.getDryBaseline(constraints, baseline);

  // A hot reload can change what keepTogether returns.
  @override
  void reassemble() {
    _inputs = null;
    super.reassemble();
  }

  // A font that loads late changes every measure.
  @override
  void systemFontsDidChange() {
    super.systemFontsDidChange();
    _constraints = null;
    _oneLineWidth = null;
  }
}

/// Two neighboring words that should share a line.
@immutable
class _Pair {
  const _Pair(this.start, this.firstEnd, this.end);

  final int start;
  final int firstEnd;
  final int end;
}

/// What is wrong with the lines of a layout.
@immutable
class _Lines {
  const _Lines({
    required this.orphan,
    required this.splitPairs,
    required this.splitsLastPair,
    required this.brokenWords,
  });

  /// Whether the last line holds a single word.
  final bool orphan;

  /// The pairs to keep together that are split, by where they start.
  final Set<int> splitPairs;

  /// Whether the last two words are split.
  final bool splitsLastPair;

  /// Where a line ends in the middle of a word.
  final Set<int> brokenWords;

  bool get isClean => !orphan && splitPairs.isEmpty;

  /// Whether these lines fix something of [plain] and make nothing worse.
  bool improves(_Lines plain) =>
      (plain.orphan || !orphan) &&
      plain.splitPairs.containsAll(splitPairs) &&
      (plain.splitsLastPair || !splitsLastPair) &&
      plain.brokenWords.containsAll(brokenWords) &&
      isBetterThan(plain);

  /// An orphan counts more than any number of split pairs.
  bool isBetterThan(_Lines other) => orphan == other.orphan
      ? splitPairs.length < other.splitPairs.length
      : !orphan;
}

/// Everything in a paragraph that decides where its lines break.
///
/// Read from the paragraph instead of the [Text], so it already includes the
/// ambient style and the accessibility settings.
@immutable
class _Inputs {
  _Inputs.of(RenderParagraph paragraph)
      : text = paragraph.text,
        textAlign = paragraph.textAlign,
        textDirection = paragraph.textDirection,
        textScaler = paragraph.textScaler,
        maxLines = paragraph.maxLines,
        overflow = paragraph.overflow,
        softWrap = paragraph.softWrap,
        locale = paragraph.locale,
        strutStyle = paragraph.strutStyle,
        textWidthBasis = paragraph.textWidthBasis,
        textHeightBehavior = paragraph.textHeightBehavior;

  final InlineSpan text;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final int? maxLines;
  final TextOverflow overflow;
  final bool softWrap;
  final Locale? locale;
  final StrutStyle? strutStyle;
  final TextWidthBasis textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;

  @override
  bool operator ==(Object other) =>
      other is _Inputs &&
      other.text == text &&
      other.textAlign == textAlign &&
      other.textDirection == textDirection &&
      other.textScaler == textScaler &&
      other.maxLines == maxLines &&
      other.overflow == overflow &&
      other.softWrap == softWrap &&
      other.locale == locale &&
      other.strutStyle == strutStyle &&
      other.textWidthBasis == textWidthBasis &&
      other.textHeightBehavior == textHeightBehavior;

  @override
  int get hashCode => Object.hash(
        text,
        textAlign,
        textDirection,
        textScaler,
        maxLines,
        overflow,
        softWrap,
        locale,
        strutStyle,
        textWidthBasis,
        textHeightBehavior,
      );
}
