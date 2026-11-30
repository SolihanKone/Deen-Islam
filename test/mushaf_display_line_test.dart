import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:deen_connect/features/quran/domain/mushaf_display_line.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every mushaf page has a plausible line count', () {
    final odd = <String>[];
    for (var page = 1; page <= 604; page++) {
      final lines = mushafDisplayLines(page);
      final text =
          lines.where((line) => line.kind == MushafDisplayKind.text).length;
      final min = page <= 2 ? 4 : 8;
      final max = 16;
      if (text < min || text > max || lines.isEmpty) {
        odd.add('page $page text=$text total=${lines.length}');
      }
    }
    expect(odd, isEmpty, reason: odd.join('\n'));
  });

  test('page 566 text lines share one width', () async {
    const page = 566;
    final id = page.toString().padLeft(3, '0');
    final bytes = await rootBundle.load(
      'packages/qcf_quran/assets/fonts/qcf4/QCF4${id}_X-Regular.woff',
    );
    final family = 'QCF_P${id}_probe';
    final loader = FontLoader(family)..addFont(Future.value(bytes));
    await loader.load();

    final widths = <double>[];
    for (final line in mushafDisplayLines(page)) {
      if (line.kind != MushafDisplayKind.text) continue;
      final painter = TextPainter(
        text: TextSpan(
          text: line.glyphs,
          style: TextStyle(fontFamily: family, fontSize: 100, height: 1),
        ),
        textDirection: TextDirection.rtl,
        textScaler: TextScaler.noScaling,
        maxLines: 1,
      )..layout();
      widths.add(painter.width);
    }

    final maxWidth = widths.reduce((a, b) => a > b ? a : b);
    final minWidth = widths.reduce((a, b) => a < b ? a : b);
    expect(widths.length, inInclusiveRange(12, 15));
    expect(minWidth / maxWidth, greaterThan(0.9));
  });

  test('madinah pages keep the 15-line frame', () {
    final odd = <String>[];
    var fullPages = 0;
    for (var page = 1; page <= 604; page++) {
      final total = mushafDisplayLines(page).length;
      if (page <= 2) {
        if (total < 6 || total > 10) odd.add('page $page total=$total');
      } else if (total < 13 || total > 15) {
        odd.add('page $page total=$total');
      }
      if (total == 15) fullPages++;
    }
    expect(odd, isEmpty, reason: odd.join('\n'));
    expect(fullPages, greaterThan(580));
  });

  test('surah 9 has a header and no basmala', () {
    List<MushafDisplayLine>? opening;
    for (var page = 1; page <= 604; page++) {
      final lines = mushafDisplayLines(page);
      if (lines.isNotEmpty &&
          lines.first.kind == MushafDisplayKind.surahHeader &&
          lines.first.surahNumber == 9) {
        opening = lines;
        break;
      }
    }
    expect(opening, isNotNull);
    expect(
      opening!.any((line) => line.kind == MushafDisplayKind.basmala),
      isFalse,
    );
  });
}
