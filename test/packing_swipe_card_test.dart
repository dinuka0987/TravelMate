import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/widgets/swipe_action_card.dart';

void main() {
  for (final right in [false, true]) {
    testWidgets(
      'packing swipe ${right ? 'right' : 'left'} fills the revealed area',
      (tester) async {
        var edited = false;
        var deleted = false;
        const boundaryKey = Key('swipe_pixels');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 340,
                  height: 100,
                  child: RepaintBoundary(
                    key: boundaryKey,
                    child: SwipeActionCard(
                      dismissibleKey: const Key('swipe'),
                      enabled: true,
                      editBackground: const ColoredBox(color: Colors.green),
                      deleteBackground: const ColoredBox(color: Colors.red),
                      onEdit: () => edited = true,
                      onDelete: () async => deleted = true,
                      child: const SizedBox(
                        height: 100,
                        child: ColoredBox(color: Colors.grey),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final surface = find.byKey(boundaryKey);
        final gesture = await tester.startGesture(tester.getCenter(surface));
        await gesture.moveBy(Offset(right ? 20 : -20, 0));
        await tester.pump();
        await gesture.moveBy(Offset(right ? 200 : -200, 0));
        await tester.pump();
        final boundary = tester.renderObject<RenderRepaintBoundary>(surface);
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          for (final corner in [
            0,
            image.width - 1,
            (image.height - 1) * image.width,
            image.width * image.height - 1,
          ]) {
            expect(
              pixels.getUint8(corner * 4 + 3),
              0,
              reason:
                  'The swipe background must stay inside the rounded border',
            );
          }
          for (final x in right ? [20, 70, 120, 170] : [170, 220, 270, 320]) {
            final offset = (10 * image.width + x) * 4;
            final color = Color.fromARGB(
              pixels.getUint8(offset + 3),
              pixels.getUint8(offset),
              pixels.getUint8(offset + 1),
              pixels.getUint8(offset + 2),
            );
            expect(
              color.toARGB32(),
              (right ? Colors.green : Colors.red).toARGB32(),
              reason: 'No blank gap at x=$x in the revealed background',
            );
          }
          image.dispose();
        });
        await gesture.up();
        await tester.pumpAndSettle();
        expect(edited, right);
        expect(deleted, !right);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
