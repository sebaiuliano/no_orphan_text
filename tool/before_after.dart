// Draws doc/before_after.png. Run: flutter test tool/before_after.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_orphan_text/no_orphan_text.dart';

const _ink = Color(0xFF1B2430);
const _style = TextStyle(
  fontFamily: 'Roboto',
  fontSize: 20,
  height: 1.4,
  color: _ink,
);
const _text = Text(
  'Your table is ready and the kitchen closes at midnight',
  style: _style,
);

Widget _card(String label, Color color, Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: _style.copyWith(fontSize: 14, color: color)),
        const SizedBox(height: 8),
        Container(
          width: 265,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            border: Border.all(color: color, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: child,
        ),
      ],
    );

void main() {
  testWidgets('before and after', (tester) async {
    final root = Platform.environment['FLUTTER_ROOT']!;
    final font = File(
      '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
    ).readAsBytesSync();
    await tester.runAsync(
      (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(font))))
          .load,
    );
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: Container(
              color: const Color(0xFFF4F6F8),
              padding: const EdgeInsets.all(24),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _card('Text', const Color(0xFFB3401F), _text),
                  const SizedBox(width: 24),
                  _card(
                    'NoOrphanText',
                    const Color(0xFF1F7A4D),
                    const NoOrphanText(child: _text),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('doc/before_after.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  });
}
