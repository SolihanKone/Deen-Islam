import 'mushaf_display_line.dart';
import 'mushaf_navigation.dart';

enum MushafReadKind { page, header, basmala, ayah }

/// One block in the translation reading list.
class MushafReadBlock {
  const MushafReadBlock.page(this.page)
    : kind = MushafReadKind.page,
      surah = null,
      ayah = null;

  const MushafReadBlock.header(this.page, int this.surah)
    : kind = MushafReadKind.header,
      ayah = null;

  const MushafReadBlock.basmala(this.page, int this.surah)
    : kind = MushafReadKind.basmala,
      ayah = null;

  const MushafReadBlock.ayah(this.page, int this.surah, int this.ayah)
    : kind = MushafReadKind.ayah;

  final MushafReadKind kind;
  final int page;
  final int? surah;
  final int? ayah;
}

/// Flat order of the mushaf used when translation is on.
///
/// Each ayah appears once, as a whole verse, in mushaf order. Page labels,
/// surah headers, and basmala stay between the verses they introduce.
class MushafReadingIndex {
  const MushafReadingIndex({
    required this.blocks,
    required this.pageIndex,
    required this.playbackIndex,
  });

  final List<MushafReadBlock> blocks;

  /// Entry index of each page label. Index 0 is unused.
  final List<int> pageIndex;

  /// Playback item key to entry index.
  final Map<String, int> playbackIndex;

  int indexForPage(int page) {
    final clamped = page.clamp(1, pageIndex.length - 1);
    return pageIndex[clamped];
  }

  int? indexForItem(MushafPlaybackItem item) {
    if (item.isBismillah) return playbackIndex['b:${item.surah}'];
    return playbackIndex['a:${item.surah}:${item.ayah}'];
  }
}

MushafReadingIndex? _readingIndex;

/// Cached reading order for all 604 pages.
MushafReadingIndex mushafReadingIndex() {
  final cached = _readingIndex;
  if (cached != null) return cached;

  final blocks = <MushafReadBlock>[];
  final pageIndex = List<int>.filled(605, 0);
  final playbackIndex = <String, int>{};
  final seenAyah = <String>{};

  for (var page = 1; page <= 604; page++) {
    pageIndex[page] = blocks.length;
    blocks.add(MushafReadBlock.page(page));
    for (final line in mushafDisplayLines(page)) {
      switch (line.kind) {
        case MushafDisplayKind.surahHeader:
          blocks.add(MushafReadBlock.header(page, line.surahNumber!));
        case MushafDisplayKind.basmala:
          final surah = line.surahNumber!;
          playbackIndex['b:$surah'] = blocks.length;
          blocks.add(MushafReadBlock.basmala(page, surah));
        case MushafDisplayKind.text:
          for (final segment in line.segments) {
            final key = '${segment.surah}:${segment.ayah}';
            if (!seenAyah.add(key)) continue;
            playbackIndex['a:${segment.surah}:${segment.ayah}'] = blocks.length;
            blocks.add(MushafReadBlock.ayah(page, segment.surah, segment.ayah));
          }
      }
    }
  }

  final index = MushafReadingIndex(
    blocks: blocks,
    pageIndex: pageIndex,
    playbackIndex: playbackIndex,
  );
  _readingIndex = index;
  return index;
}
