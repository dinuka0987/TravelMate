import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/theme/app_theme.dart';
import 'package:travelmate/core/widgets/app_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every bundled icon decodes at 24px and 18px in light/dark palettes',
    () async {
      for (final path in [
        'C:/Windows/Fonts/segoeui.ttf',
        '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      ]) {
        final file = File(path);
        if (await file.exists()) {
          await (FontLoader(
            'IconPreview',
          )..addFont(file.readAsBytes().then(ByteData.sublistView))).load();
          break;
        }
      }
      final manifest = jsonDecode(
        await File('config/altered-icons.json').readAsString(),
      ) as Map<String, dynamic>;
      final names =
          (manifest['icons'] as Map).values.cast<String>().toSet().toList()
            ..sort();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final pictures = <ui.Picture>[];
      final paragraphs = <ui.Paragraph>[];
      const columns = 8, cellWidth = 96, cellHeight = 76, heading = 48;
      final rows = (names.length / columns).ceil();
      final panelHeight = rows * cellHeight + heading;
      for (var panel = 0; panel < 2; panel++) {
        final offset = panel * panelHeight;
        final dark = panel == 1;
        final ink = dark ? const Color(0xFF99F6E4) : const Color(0xFF0F766E);
        canvas.drawRect(
          Rect.fromLTWH(
            0,
            offset.toDouble(),
            columns * cellWidth.toDouble(),
            panelHeight.toDouble(),
          ),
          Paint()
            ..color = dark ? const Color(0xFF10201E) : const Color(0xFFF5FCFA),
        );
        void text(
          String value,
          double x,
          double y,
          double width, {
          double fontSize = 10,
        }) {
          final builder =
              ui.ParagraphBuilder(
                  ui.ParagraphStyle(
                    fontSize: fontSize,
                    textAlign: TextAlign.center,
                    fontFamily: 'IconPreview',
                  ),
                )
                ..pushStyle(ui.TextStyle(color: ink))
                ..addText(value);
          final paragraph = builder.build()
            ..layout(ui.ParagraphConstraints(width: width));
          canvas.drawParagraph(paragraph, Offset(x, y));
          paragraphs.add(paragraph);
        }

        text(
          dark ? 'Altered Icons · Dark' : 'Altered Icons · Light',
          0,
          offset + 12.0,
          columns * cellWidth.toDouble(),
          fontSize: 18,
        );
        for (var index = 0; index < names.length; index++) {
          final asset = 'assets/icons/altered/${names[index]}.svg';
          final source = await rootBundle.loadString(asset);
          expect(source, contains('viewBox="0 0 24 24"'), reason: asset);
          final info = await vg.loadPicture(
            SvgStringLoader(source, theme: SvgTheme(currentColor: ink)),
            null,
          );
          expect(info.size, const Size(24, 24), reason: asset);
          final x = (index % columns) * cellWidth.toDouble(),
              y = offset + heading + (index ~/ columns) * cellHeight.toDouble();
          for (final size in [24.0, 18.0]) {
            canvas.save();
            canvas.translate(x + (size == 24 ? 22 : 58), y + 8);
            canvas.scale(size / 24);
            canvas.drawPicture(info.picture);
            canvas.restore();
          }
          text(names[index], x, y + 40, cellWidth.toDouble());
          pictures.add(info.picture);
        }
      }
      final picture = recorder.endRecording();
      final preview = await picture.toImage(
        columns * cellWidth,
        panelHeight * 2,
      );
      final pixels = await preview.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      for (var panel = 0; panel < 2; panel++) {
        final background = panel == 0 ? [245, 252, 250] : [16, 32, 30];
        for (var index = 0; index < names.length; index++) {
          final left = (index % columns) * cellWidth + 22;
          final top =
              panel * panelHeight +
              heading +
              (index ~/ columns) * cellHeight +
              8;
          var painted = 0;
          for (var y = top; y < top + 24; y++) {
            for (var x = left; x < left + 24; x++) {
              final at = (y * columns * cellWidth + x) * 4;
              final difference =
                  (pixels!.getUint8(at) - background[0]).abs() +
                  (pixels.getUint8(at + 1) - background[1]).abs() +
                  (pixels.getUint8(at + 2) - background[2]).abs();
              if (difference > 30) painted++;
            }
          }
          expect(
            painted,
            greaterThan(8),
            reason: '${names[index]} must visibly render in panel $panel',
          );
        }
      }
      final bytes = await preview.toByteData(format: ui.ImageByteFormat.png);
      await File('build/altered-icons-preview.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      preview.dispose();
      picture.dispose();
      for (final source in pictures) {
        source.dispose();
      }
      for (final label in paragraphs) {
        label.dispose();
      }
      expect(
        await rootBundle.loadString('assets/icons/altered/LICENSE.md'),
        contains('Copyright (c) 2025 dot-alter'),
      );
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'SVG icons inherit $brightness theme size, color and semantic labels',
      (tester) async {
        final colors = travelMateTheme(brightness).colorScheme;
        await tester.pumpWidget(
          MaterialApp(
            theme: travelMateTheme(brightness),
            home: Scaffold(
              body: Center(
                child: IconTheme.merge(
                  data: const IconThemeData(size: 32),
                  child: const AppIcon(
                    AppIcons.home,
                    semanticLabel: 'Home destination',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
        expect(svg.width, 32);
        expect(
          svg.colorFilter,
          ColorFilter.mode(colors.onSurface, BlendMode.srcIn),
        );
        expect(svg.semanticsLabel, 'Home destination');
        expect(svg.excludeFromSemantics, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'decorative icons preserve disabled opacity without duplicate semantics',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: IconTheme(
              data: IconThemeData(color: Colors.red, opacity: 0.4, size: 20),
              child: AppIcon(AppIcons.delete_outline),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
      expect(
        svg.colorFilter,
        ColorFilter.mode(Colors.red.withValues(alpha: 0.4), BlendMode.srcIn),
      );
      expect(svg.excludeFromSemantics, isTrue);
    },
  );

  testWidgets(
    'back arrows mirror in RTL and framework AppBars use the same family',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: travelMateTheme(Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              appBar: AppBar(leading: BackButton(onPressed: () {})),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) => widget is AppIcon && widget.glyph == AppIcons.arrow_back,
        ),
        findsOneWidget,
      );
      final mirrored = tester
          .widgetList<Transform>(find.byType(Transform))
          .any((widget) => widget.transform.storage[0] == -1);
      expect(mirrored, isTrue);
    },
  );
}
