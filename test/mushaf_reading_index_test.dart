import 'package:deen_connect/features/quran/domain/mushaf_reading_index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('translation reading lists each ayah once, in mushaf order', () {
    final index = mushafReadingIndex();
    final ayahs = index.blocks.where(
      (block) => block.kind == MushafReadKind.ayah,
    );
    final headers = index.blocks.where(
      (block) => block.kind == MushafReadKind.header,
    );
    final basmala = index.blocks.where(
      (block) => block.kind == MushafReadKind.basmala,
    );
    final pages = index.blocks.where(
      (block) => block.kind == MushafReadKind.page,
    );

    expect(ayahs.length, 6236);
    expect(headers.length, 114);
    expect(basmala.length, 112);
    expect(pages.length, 604);
    expect(index.playbackIndex.length, 6236 + 112);

    var lastPage = 0;
    for (final block in index.blocks) {
      expect(block.page, greaterThanOrEqualTo(lastPage));
      lastPage = block.page;
    }

    for (var page = 1; page < 604; page++) {
      expect(index.pageIndex[page + 1], greaterThan(index.pageIndex[page]));
    }

    final seen = <String>{};
    for (final block in ayahs) {
      expect(seen.add('${block.surah}:${block.ayah}'), isTrue);
    }

    final tawbah = index.blocks.indexWhere(
      (block) => block.kind == MushafReadKind.header && block.surah == 9,
    );
    expect(tawbah, greaterThan(0));
    expect(
      index.blocks
          .skip(tawbah)
          .take(3)
          .any(
            (block) => block.kind == MushafReadKind.basmala && block.surah == 9,
          ),
      isFalse,
    );
    expect(index.playbackIndex.containsKey('b:9'), isFalse);
    expect(index.playbackIndex.containsKey('b:1'), isFalse);
    expect(
      index.indexForItem((isBismillah: false, surah: 2, ayah: 255)),
      isNotNull,
    );
  });
}
