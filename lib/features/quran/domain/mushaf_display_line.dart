import 'package:qcf_quran/qcf_quran.dart';

/// One ayah's glyphs on a justified mushaf line.
class MushafDisplaySegment {
  const MushafDisplaySegment({
    required this.surah,
    required this.ayah,
    required this.glyphs,
  });

  final int surah;
  final int ayah;
  final String glyphs;
}

enum MushafDisplayKind { surahHeader, basmala, text }

/// One visual row of a Madinah page.
///
/// Text rows follow the QCF page font's own line breaks, so full lines share
/// one width at one font size.
class MushafDisplayLine {
  const MushafDisplayLine._({
    required this.kind,
    this.surahNumber,
    this.segments = const [],
  });

  const MushafDisplayLine.header(int surah)
    : this._(kind: MushafDisplayKind.surahHeader, surahNumber: surah);

  const MushafDisplayLine.basmala(int surah)
    : this._(kind: MushafDisplayKind.basmala, surahNumber: surah);

  const MushafDisplayLine.text(List<MushafDisplaySegment> segments)
    : this._(kind: MushafDisplayKind.text, segments: segments);

  final MushafDisplayKind kind;
  final int? surahNumber;
  final List<MushafDisplaySegment> segments;

  String get glyphs => segments.map((segment) => segment.glyphs).join();

  bool containsAyah(int surah, int ayah) => segments.any(
    (segment) => segment.surah == surah && segment.ayah == ayah,
  );
}

/// Basmala from the QCF page-1 font. Centered, not stretched to the line width.
const kMushafBasmalaGlyphs = '\u0020\uFC41\u0020\u0020\uFC42\uFC43\uFC44';

final _displayLineCache = <int, List<MushafDisplayLine>>{};

/// Justified rows for a Madinah page, including surah headers and basmala.
List<MushafDisplayLine> mushafDisplayLines(int pageNumber) {
  final cached = _displayLineCache[pageNumber];
  if (cached != null) return cached;

  final lines = <MushafDisplayLine>[];
  final pending = <MushafDisplaySegment>[];

  void flush() {
    if (pending.isEmpty) return;
    lines.add(MushafDisplayLine.text(List<MushafDisplaySegment>.of(pending)));
    pending.clear();
  }

  final ranges = getPageData(pageNumber);
  for (final range in ranges) {
    final surah = int.parse(range['surah'].toString());
    final start = int.parse(range['start'].toString());
    final end = int.parse(range['end'].toString());

    if (start == 1) {
      flush();
      lines.add(MushafDisplayLine.header(surah));
      if (surah != 1 && surah != 9) {
        lines.add(MushafDisplayLine.basmala(surah));
      }
    }

    for (var ayah = start; ayah <= end; ayah++) {
      final raw = getVerseQCF(surah, ayah);
      final parts = raw.split('\n');
      for (var i = 0; i < parts.length; i++) {
        final startsNewLine = i > 0 || raw.startsWith('\n');
        if (startsNewLine) flush();
        final part = parts[i];
        if (part.isEmpty) continue;
        pending.add(
          MushafDisplaySegment(surah: surah, ayah: ayah, glyphs: part),
        );
      }
    }
  }
  flush();

  _displayLineCache[pageNumber] = lines;
  return lines;
}
