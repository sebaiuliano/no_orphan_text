import 'package:flutter/widgets.dart';
import 'package:no_orphan_text/no_orphan_text.dart';

void main() => runApp(const ExampleApp());

const _texts = [
  // Ends with a single word.
  'The library is open every day except Sunday',
  // Splits "28 November".
  'The street market runs from 28 November to 4 December',
  // Already ends well, so it stays the same.
  'Bring a light jacket because the evenings by the lake can get cold',
];

const _ink = Color(0xFF1B2430);
const _accent = Color(0xFF1F7A4D);
const _months = {'November', 'December'};

/// Keeps "28 November" on one line.
bool _dayAndMonth(String word, String nextWord) =>
    int.tryParse(word) != null && _months.contains(nextWord);

/// Shows each text with [Text] and with [NoOrphanText].
class ExampleApp extends StatelessWidget {
  /// Creates the example.
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      color: _accent,
      textStyle: const TextStyle(fontSize: 16, height: 1.4, color: _ink),
      builder: (context, _) => const ColoredBox(
        color: Color(0xFFF4F6F8),
        child: SafeArea(child: _Comparison()),
      ),
    );
  }
}

class _Comparison extends StatefulWidget {
  const _Comparison();

  @override
  State<_Comparison> createState() => _ComparisonState();
}

class _ComparisonState extends State<_Comparison> {
  double _width = 270;

  void _resize(DragUpdateDetails details) {
    setState(() => _width = (_width + details.delta.dx).clamp(120, 340));
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: _resize,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Drag sideways to change the width: ${_width.round()}'),
          const SizedBox(height: 16),
          for (final text in _texts) ...[
            _Sample(label: 'Text', width: _width, child: Text(text)),
            _Sample(
              label: 'NoOrphanText',
              width: _width,
              child: NoOrphanText(
                keepTogether: _dayAndMonth,
                child: Text(text),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _Sample extends StatelessWidget {
  const _Sample({
    required this.label,
    required this.width,
    required this.child,
  });

  final String label;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: _accent)),
          Container(
            width: width,
            color: const Color(0xFFFFFFFF),
            child: child,
          ),
        ],
      ),
    );
  }
}
