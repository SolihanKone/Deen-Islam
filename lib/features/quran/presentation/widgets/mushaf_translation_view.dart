import 'package:flutter/material.dart';
import 'package:quran/quran.dart' as q;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/mushaf_display_line.dart';
import '../../domain/mushaf_navigation.dart';
import '../../domain/mushaf_reading_index.dart';
import 'madinah_surah_header.dart';
import 'mushaf_zoom_view.dart';

/// One vertical list: each ayah, then its translation.
class MushafTranslationView extends StatelessWidget {
  const MushafTranslationView({
    super.key,
    required this.controller,
    required this.positions,
    required this.initialIndex,
    required this.fontScale,
    required this.translation,
    required this.accentColor,
    this.playingItem,
    this.onPlaybackItemTap,
  });

  final ItemScrollController controller;
  final ItemPositionsListener positions;
  final int initialIndex;
  final double fontScale;
  final q.Translation translation;
  final Color accentColor;
  final MushafPlaybackItem? playingItem;
  final void Function(MushafPlaybackItem item)? onPlaybackItemTap;

  @override
  Widget build(BuildContext context) {
    final index = mushafReadingIndex();
    return ScrollablePositionedList.builder(
      itemScrollController: controller,
      itemPositionsListener: positions,
      initialScrollIndex: initialIndex,
      initialAlignment: 0,
      itemCount: index.blocks.length,
      addAutomaticKeepAlives: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 28),
      itemBuilder: (context, i) {
        final block = index.blocks[i];
        return RepaintBoundary(
          child: _MushafReadTile(
            block: block,
            fontScale: fontScale,
            translation: translation,
            accentColor: accentColor,
            playingItem: playingItem,
            onPlaybackItemTap: onPlaybackItemTap,
          ),
        );
      },
    );
  }
}

class _MushafReadTile extends StatelessWidget {
  const _MushafReadTile({
    required this.block,
    required this.fontScale,
    required this.translation,
    required this.accentColor,
    required this.playingItem,
    required this.onPlaybackItemTap,
  });

  final MushafReadBlock block;
  final double fontScale;
  final q.Translation translation;
  final Color accentColor;
  final MushafPlaybackItem? playingItem;
  final void Function(MushafPlaybackItem item)? onPlaybackItemTap;

  @override
  Widget build(BuildContext context) {
    return switch (block.kind) {
      MushafReadKind.page => _PageMark(page: block.page),
      MushafReadKind.header => Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
        child: MadinahSurahHeader(
          surahNumber: block.surah!,
          accentColor: accentColor,
        ),
      ),
      MushafReadKind.basmala => _BasmalaTile(
        fontScale: fontScale,
        accentColor: accentColor,
        playing: _bismillahPlaying,
        onTap: onPlaybackItemTap == null
            ? null
            : () => onPlaybackItemTap!((
                isBismillah: true,
                surah: block.surah!,
                ayah: null,
              )),
      ),
      MushafReadKind.ayah => _AyahTile(
        surah: block.surah!,
        ayah: block.ayah!,
        fontScale: fontScale,
        translation: translation,
        playing: _ayahPlaying,
        onTap: onPlaybackItemTap == null
            ? null
            : () => onPlaybackItemTap!((
                isBismillah: false,
                surah: block.surah!,
                ayah: block.ayah,
              )),
      ),
    };
  }

  bool get _bismillahPlaying {
    final item = playingItem;
    return item != null && item.isBismillah && item.surah == block.surah;
  }

  bool get _ayahPlaying {
    final item = playingItem;
    return item != null &&
        !item.isBismillah &&
        item.surah == block.surah &&
        item.ayah == block.ayah;
  }
}

class _PageMark extends StatelessWidget {
  const _PageMark({required this.page});

  final int page;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final line = scheme.outlineVariant.withValues(alpha: 0.7);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, page == 1 ? 8 : 18, 20, 8),
      child: Row(
        children: [
          Expanded(child: Divider(color: line, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              mushafArabicIndic(page),
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
          Expanded(child: Divider(color: line, height: 1)),
        ],
      ),
    );
  }
}

class _BasmalaTile extends StatelessWidget {
  const _BasmalaTile({
    required this.fontScale,
    required this.accentColor,
    required this.playing,
    this.onTap,
  });

  final double fontScale;
  final Color accentColor;
  final bool playing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      kMushafBasmalaGlyphs.trim(),
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontFamily: 'QCF_P001',
        package: 'qcf_quran',
        fontSize: 30 * fontScale,
        height: 1.5,
        color: accentColor,
        backgroundColor: playing ? accentColor.withValues(alpha: 0.16) : null,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: onTap == null
          ? text
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: text,
            ),
    );
  }
}

class _AyahTile extends StatelessWidget {
  const _AyahTile({
    required this.surah,
    required this.ayah,
    required this.fontScale,
    required this.translation,
    required this.playing,
    this.onTap,
  });

  final int surah;
  final int ayah;
  final double fontScale;
  final q.Translation translation;
  final bool playing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final arabic = q.getVerse(surah, ayah, verseEndSymbol: true);
    final meaning = q
        .getVerseTranslation(surah, ayah, translation: translation)
        .trim();
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: playing
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.45),
          width: playing ? 1.6 : 1,
        ),
        color: playing
            ? scheme.primary.withValues(alpha: 0.1)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            arabic,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            textScaler: TextScaler.noScaling,
            style: AppTheme.arabicText(
              context,
              fontSize: 26 * fontScale,
            ).copyWith(height: 1.9, fontWeight: FontWeight.w600),
          ),
          if (meaning.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              meaning,
              textAlign: TextAlign.center,
              textScaler: TextScaler.noScaling,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.45,
                fontSize: 15 * fontScale,
                fontWeight: playing ? FontWeight.w700 : FontWeight.w500,
                color: playing ? scheme.onSurface : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return tile;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: tile,
    );
  }
}
