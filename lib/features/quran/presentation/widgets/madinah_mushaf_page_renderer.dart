import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:qcf_quran/qcf_quran.dart';
import 'package:quran/quran.dart' as q;

import '../../domain/models/mushaf_page_model.dart';
import '../../domain/mushaf_display_line.dart';
import '../../domain/mushaf_navigation.dart';
import 'madinah_surah_header.dart';

/// Side inset of Quran text. The surah header uses the full page width.
const kMushafHorizontalPadding = 6.0;

/// Estimated height of one interleaved translation block (for scroll math).
const kMushafTranslationBlockEstimate = 64.0;

/// Extra room inside a text row so marks are not clipped by the next line.
const _lineBoxFactor = 1.08;

/// Shared size for every text row on a page, fitted to the device.
class MushafPageLayout {
  const MushafPageLayout({
    required this.lines,
    required this.fontSize,
    required this.textLineHeight,
    required this.headerHeight,
    required this.contentHeight,
    required this.boxHeight,
    required this.topInset,
    required this.spreadLines,
    required this.fontScale,
    required this.showTranslation,
  });

  final List<MushafDisplayLine> lines;
  final double fontSize;
  final double textLineHeight;
  final double headerHeight;
  final double contentHeight;

  /// Viewport-tall when the page fits. Taller when the font is enlarged.
  /// Null while translations are shown, so the column can grow with the text.
  final double? boxHeight;
  final double topInset;

  /// Extra height is shared between the rows so the page fills the screen.
  final bool spreadLines;
  final double fontScale;
  final bool showTranslation;

  double slotFor(MushafDisplayLine line) =>
      line.kind == MushafDisplayKind.surahHeader
      ? headerHeight
      : textLineHeight;

  int? lineIndexFor(MushafPlaybackItem? item) {
    if (item == null) return null;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (item.isBismillah && line.kind == MushafDisplayKind.basmala) {
        if (line.surahNumber == item.surah) return i;
      } else if (!item.isBismillah &&
          item.ayah != null &&
          line.kind == MushafDisplayKind.text &&
          line.containsAyah(item.surah, item.ayah!)) {
        return i;
      }
    }
    return null;
  }

  int? lastLineIndexFor(MushafPlaybackItem? item) {
    if (item == null) return null;
    int? last;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (item.isBismillah && line.kind == MushafDisplayKind.basmala) {
        if (line.surahNumber == item.surah) last = i;
      } else if (!item.isBismillah &&
          item.ayah != null &&
          line.kind == MushafDisplayKind.text &&
          line.containsAyah(item.surah, item.ayah!)) {
        last = i;
      }
    }
    return last;
  }

  bool ayahContinuesAfter(int lineIndex, int surah, int ayah) {
    for (var i = lineIndex + 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.kind == MushafDisplayKind.surahHeader ||
          line.kind == MushafDisplayKind.basmala) {
        return false;
      }
      if (line.containsAyah(surah, ayah)) return true;
    }
    return false;
  }

  double translationExtra(int lineIndex) {
    if (!showTranslation) return 0;
    final line = lines[lineIndex];
    if (line.kind != MushafDisplayKind.text) return 0;
    final seen = <String>{};
    var extra = 0.0;
    for (final segment in line.segments) {
      final key = '${segment.surah}:${segment.ayah}';
      if (!seen.add(key)) continue;
      if (!ayahContinuesAfter(lineIndex, segment.surah, segment.ayah)) {
        extra += kMushafTranslationBlockEstimate * fontScale;
      }
    }
    return extra;
  }

  double offsetToLine(int lineIndex) {
    var y = 0.0;
    for (var i = 0; i < lineIndex && i < lines.length; i++) {
      y += slotFor(lines[i]);
      y += translationExtra(i);
    }
    return y;
  }

  double blockHeight(MushafPlaybackItem item) {
    final first = lineIndexFor(item);
    final last = lastLineIndexFor(item);
    if (first == null || last == null) return textLineHeight;
    final top = offsetToLine(first);
    var bottom = offsetToLine(last) + slotFor(lines[last]);
    if (showTranslation &&
        !item.isBismillah &&
        item.ayah != null &&
        !ayahContinuesAfter(last, item.surah, item.ayah!)) {
      bottom += kMushafTranslationBlockEstimate * fontScale;
    }
    return math.max(textLineHeight, bottom - top);
  }
}

class _GlyphProbe {
  static final _widthAt100 = <int, double>{};
  static final _heightAt100 = <int, double>{};

  static (double, double) measure(
    int pageNumber,
    String fontFamily, {
    bool force = false,
  }) {
    if (!force && _widthAt100.containsKey(pageNumber)) {
      return (_widthAt100[pageNumber]!, _heightAt100[pageNumber]!);
    }

    var maxWidth = 0.0;
    var lineHeight = 100.0;
    final style = TextStyle(
      fontFamily: fontFamily,
      package: 'qcf_quran',
      fontSize: 100,
      height: 1,
      letterSpacing: 0,
      wordSpacing: 0,
    );
    for (final line in mushafDisplayLines(pageNumber)) {
      if (line.kind != MushafDisplayKind.text || line.glyphs.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: line.glyphs, style: style),
        textDirection: TextDirection.rtl,
        textScaler: TextScaler.noScaling,
        maxLines: 1,
      )..layout();
      if (painter.width > maxWidth) maxWidth = painter.width;
      if (painter.height > 1) lineHeight = painter.height;
    }

    // Justified QCF lines are about this wide at font size 100 before the
    // page font has finished loading.
    if (maxWidth < 1) maxWidth = 1650;
    _widthAt100[pageNumber] = maxWidth;
    _heightAt100[pageNumber] = lineHeight;
    return (maxWidth, lineHeight);
  }
}

MushafPageLayout mushafPageLayout({
  required int pageNumber,
  required String fontFamily,
  required double viewportWidth,
  required double viewportHeight,
  required double fontScale,
  required bool showTranslation,
  double horizontalPadding = kMushafHorizontalPadding,
}) {
  final lines = mushafDisplayLines(pageNumber);
  final (widthAt100, heightAt100) = _GlyphProbe.measure(pageNumber, fontFamily);
  final contentWidth = math.max(1.0, viewportWidth - horizontalPadding * 2);
  final widthFont = 100 * contentWidth * 0.995 / widthAt100;
  final textSlotAtFit = widthFont * (heightAt100 / 100) * _lineBoxFactor;
  final headerAtFit = MadinahSurahHeader.naturalHeight(viewportWidth);

  var natural = 0.0;
  for (final line in lines) {
    natural += line.kind == MushafDisplayKind.surahHeader
        ? headerAtFit
        : textSlotAtFit;
  }
  final verticalFit =
      !showTranslation && viewportHeight > 0 && natural > viewportHeight
      ? viewportHeight / natural
      : 1.0;
  final scale = verticalFit * fontScale.clamp(0.85, 1.6);
  final fontSize = widthFont * scale;
  final textLineHeight = textSlotAtFit * scale;
  final headerHeight = headerAtFit * scale;

  var contentHeight = 0.0;
  final draft = MushafPageLayout(
    lines: lines,
    fontSize: fontSize,
    textLineHeight: textLineHeight,
    headerHeight: headerHeight,
    contentHeight: 0,
    boxHeight: null,
    topInset: 0,
    spreadLines: false,
    fontScale: fontScale,
    showTranslation: showTranslation,
  );
  for (var i = 0; i < lines.length; i++) {
    contentHeight += draft.slotFor(lines[i]);
    contentHeight += draft.translationExtra(i);
  }

  final double? boxHeight;
  final double topInset;
  final bool spreadLines;
  if (showTranslation || viewportHeight <= 0) {
    boxHeight = null;
    topInset = 0;
    spreadLines = false;
  } else if (lines.length > 1 && contentHeight <= viewportHeight) {
    // Keep the glyph size that fits the width. The leftover phone height
    // goes between the rows so the page reaches the top and bottom.
    boxHeight = viewportHeight;
    topInset = 0;
    spreadLines = true;
  } else if (contentHeight < viewportHeight) {
    boxHeight = viewportHeight;
    topInset = (viewportHeight - contentHeight) / 2;
    spreadLines = false;
  } else {
    boxHeight = contentHeight;
    topInset = 0;
    spreadLines = false;
  }

  return MushafPageLayout(
    lines: lines,
    fontSize: fontSize,
    textLineHeight: textLineHeight,
    headerHeight: headerHeight,
    contentHeight: contentHeight,
    boxHeight: boxHeight,
    topInset: topInset,
    spreadLines: spreadLines,
    fontScale: fontScale,
    showTranslation: showTranslation,
  );
}

/// Renders one Madinah Mushaf page. Every text row uses the same font size.
class MadinahMushafPageRenderer extends StatefulWidget {
  const MadinahMushafPageRenderer({
    super.key,
    required this.page,
    required this.height,
    this.fontScale = 1.0,
    this.pageFitScale = 1.0,
    this.theme,
    this.accentColor,
    this.playingItem,
    this.onPlaybackItemTap,
    this.showTranslation = false,
    this.translation = q.Translation.enSaheeh,
  });

  final MushafPageModel page;
  final double height;
  final double fontScale;

  /// Scales the fitted mushaf page. 1 keeps all 15 lines on the screen.
  final double pageFitScale;
  final QcfThemeData? theme;
  final Color? accentColor;
  final MushafPlaybackItem? playingItem;
  final void Function(MushafPlaybackItem item)? onPlaybackItemTap;
  final bool showTranslation;
  final q.Translation translation;

  @override
  State<MadinahMushafPageRenderer> createState() =>
      _MadinahMushafPageRendererState();
}

class _MadinahMushafPageRendererState extends State<MadinahMushafPageRenderer> {
  var _probedWidth = 0.0;

  @override
  void initState() {
    super.initState();
    _scheduleProbe();
  }

  @override
  void didUpdateWidget(covariant MadinahMushafPageRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.pageNumber != widget.page.pageNumber) {
      _scheduleProbe();
    }
  }

  void _scheduleProbe() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshProbe());
    Future<void>.delayed(const Duration(milliseconds: 180), _refreshProbe);
  }

  void _refreshProbe() {
    if (!mounted) return;
    final width = _GlyphProbe.measure(
      widget.page.pageNumber,
      widget.page.qcfFontFamily,
      force: true,
    ).$1;
    if ((width - _probedWidth).abs() > 0.5) {
      setState(() => _probedWidth = width);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final theme = widget.theme ?? const QcfThemeData();
        final accent =
            widget.accentColor ?? Theme.of(context).colorScheme.primary;
        final viewportWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final layout = mushafPageLayout(
          pageNumber: widget.page.pageNumber,
          fontFamily: widget.page.qcfFontFamily,
          viewportWidth: viewportWidth,
          viewportHeight: widget.height,
          fontScale: widget.pageFitScale,
          showTranslation: widget.showTranslation,
          horizontalPadding: theme.horizontalPadding,
        );

        final children = <Widget>[];
        for (var i = 0; i < layout.lines.length; i++) {
          if (layout.spreadLines && i > 0) children.add(const Spacer());
          children.addAll(
            _lineChildren(
              context,
              layout: layout,
              lineIndex: i,
              theme: theme,
              accent: accent,
              viewportWidth: viewportWidth,
            ),
          );
        }

        final column = Column(
          mainAxisSize: layout.spreadLines
              ? MainAxisSize.max
              : MainAxisSize.min,
          children: children,
        );

        final page = ColoredBox(
          color: theme.pageBackgroundColor,
          child: layout.boxHeight == null
              ? column
              : SizedBox(
                  height: layout.boxHeight,
                  width: double.infinity,
                  child: Padding(
                    padding: EdgeInsets.only(top: layout.topInset),
                    child: column,
                  ),
                ),
        );

        return MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.noScaling),
          child: page,
        );
      },
    );
  }

  List<Widget> _lineChildren(
    BuildContext context, {
    required MushafPageLayout layout,
    required int lineIndex,
    required QcfThemeData theme,
    required Color accent,
    required double viewportWidth,
  }) {
    final line = layout.lines[lineIndex];
    final row = switch (line.kind) {
      MushafDisplayKind.surahHeader => SizedBox(
        height: layout.headerHeight,
        width: double.infinity,
        child: MadinahSurahHeader(
          surahNumber: line.surahNumber ?? widget.page.primarySurah,
          accentColor: accent,
          width: viewportWidth,
          frameHeight: layout.headerHeight,
        ),
      ),
      MushafDisplayKind.basmala => _BasmalaLine(
        fontSize: layout.fontSize,
        height: layout.textLineHeight,
        color: accent,
        horizontalPadding: theme.horizontalPadding,
        playing: _bismillahPlaying(line),
        background: _bismillahPlaying(line)
            ? theme.verseBackgroundColor?.call(
                line.surahNumber ?? widget.page.primarySurah,
                1,
              )
            : null,
        onTap: widget.onPlaybackItemTap == null
            ? null
            : () => widget.onPlaybackItemTap!((
                isBismillah: true,
                surah: line.surahNumber ?? widget.page.primarySurah,
                ayah: null,
              )),
      ),
      MushafDisplayKind.text => Padding(
        padding: EdgeInsets.symmetric(horizontal: theme.horizontalPadding),
        child: SizedBox(
          height: layout.textLineHeight,
          width: double.infinity,
          child: _JustifiedLine(
            segments: line.segments,
            fontFamily: widget.page.qcfFontFamily,
            fontSize: layout.fontSize,
            textColor: theme.verseTextColor,
            playingItem: widget.playingItem,
            onPlaybackItemTap: widget.onPlaybackItemTap,
            verseBackgroundColor: theme.verseBackgroundColor,
          ),
        ),
      ),
    };

    final active = switch (line.kind) {
      MushafDisplayKind.basmala => _bismillahPlaying(line),
      MushafDisplayKind.text => _lineIsPlaying(line),
      MushafDisplayKind.surahHeader => false,
    };
    final shown = _KeepPlayingVisible(active: active, child: row);

    if (!widget.showTranslation || line.kind != MushafDisplayKind.text) {
      return [shown];
    }

    final seen = <String>{};
    final extras = <Widget>[];
    for (final segment in line.segments) {
      final key = '${segment.surah}:${segment.ayah}';
      if (!seen.add(key)) continue;
      if (layout.ayahContinuesAfter(lineIndex, segment.surah, segment.ayah)) {
        continue;
      }
      final playing =
          widget.playingItem != null &&
          !widget.playingItem!.isBismillah &&
          widget.playingItem!.surah == segment.surah &&
          widget.playingItem!.ayah == segment.ayah;
      extras.add(
        _AyahTranslationText(
          surah: segment.surah,
          ayah: segment.ayah,
          translation: widget.translation,
          fontScale: widget.fontScale,
          playing: playing,
        ),
      );
    }
    return [shown, ...extras];
  }

  bool _lineIsPlaying(MushafDisplayLine line) {
    final item = widget.playingItem;
    if (item == null || item.isBismillah || item.ayah == null) return false;
    return line.containsAyah(item.surah, item.ayah!);
  }

  bool _bismillahPlaying(MushafDisplayLine line) {
    final item = widget.playingItem;
    if (item == null || !item.isBismillah) return false;
    return item.surah == (line.surahNumber ?? widget.page.primarySurah);
  }
}

class _BasmalaLine extends StatelessWidget {
  const _BasmalaLine({
    required this.fontSize,
    required this.height,
    required this.color,
    required this.horizontalPadding,
    required this.playing,
    this.background,
    this.onTap,
  });

  final double fontSize;
  final double height;
  final Color color;
  final double horizontalPadding;
  final bool playing;
  final Color? background;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      kMushafBasmalaGlyphs.trim(),
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
      style: TextStyle(
        fontFamily: 'QCF_P001',
        package: 'qcf_quran',
        fontSize: fontSize,
        height: 1,
        color: color,
        backgroundColor: playing ? background : null,
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Center(
          child: onTap == null
              ? text
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: text,
                ),
        ),
      ),
    );
  }
}

class _JustifiedLine extends StatefulWidget {
  const _JustifiedLine({
    required this.segments,
    required this.fontFamily,
    required this.fontSize,
    required this.textColor,
    this.playingItem,
    this.onPlaybackItemTap,
    this.verseBackgroundColor,
  });

  final List<MushafDisplaySegment> segments;
  final String fontFamily;
  final double fontSize;
  final Color textColor;
  final MushafPlaybackItem? playingItem;
  final void Function(MushafPlaybackItem item)? onPlaybackItemTap;
  final Color? Function(int surah, int verse)? verseBackgroundColor;

  @override
  State<_JustifiedLine> createState() => _JustifiedLineState();
}

class _JustifiedLineState extends State<_JustifiedLine> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _syncRecognizers();
  }

  @override
  void didUpdateWidget(covariant _JustifiedLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameSegments(oldWidget.segments, widget.segments) ||
        oldWidget.onPlaybackItemTap != widget.onPlaybackItemTap) {
      _disposeRecognizers();
      _syncRecognizers();
    }
  }

  bool _sameSegments(
    List<MushafDisplaySegment> a,
    List<MushafDisplaySegment> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].surah != b[i].surah || a[i].ayah != b[i].ayah) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _syncRecognizers() {
    if (widget.onPlaybackItemTap == null) return;
    for (final segment in widget.segments) {
      _recognizers.add(
        TapGestureRecognizer()
          ..onTap = () => widget.onPlaybackItemTap!((
            isBismillah: false,
            surah: segment.surah,
            ayah: segment.ayah,
          )),
      );
    }
  }

  bool _isPlaying(MushafDisplaySegment segment) {
    final item = widget.playingItem;
    if (item == null || item.isBismillah || item.ayah == null) return false;
    return item.surah == segment.surah && item.ayah == segment.ayah;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      fontFamily: widget.fontFamily,
      package: 'qcf_quran',
      fontSize: widget.fontSize,
      height: 1,
      color: widget.textColor,
      letterSpacing: 0,
      wordSpacing: 0,
    );
    final spans = <InlineSpan>[];
    for (var i = 0; i < widget.segments.length; i++) {
      final segment = widget.segments[i];
      spans.add(
        TextSpan(
          text: segment.glyphs,
          recognizer: widget.onPlaybackItemTap != null ? _recognizers[i] : null,
          style: baseStyle.copyWith(
            backgroundColor: _isPlaying(segment)
                ? widget.verseBackgroundColor?.call(segment.surah, segment.ayah)
                : null,
          ),
        ),
      );
    }

    return Center(
      child: Text.rich(
        TextSpan(children: spans),
        textAlign: TextAlign.center,
        textDirection: TextDirection.rtl,
        textScaler: TextScaler.noScaling,
        maxLines: 1,
      ),
    );
  }
}

class _AyahTranslationText extends StatelessWidget {
  const _AyahTranslationText({
    required this.surah,
    required this.ayah,
    required this.translation,
    required this.fontScale,
    this.playing = false,
  });

  final int surah;
  final int ayah;
  final q.Translation translation;
  final double fontScale;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = q
        .getVerseTranslation(surah, ayah, translation: translation)
        .trim();
    if (text.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
      child: Text(
        text,
        textAlign: TextAlign.start,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          height: 1.4,
          fontSize: 14 * fontScale,
          fontWeight: playing ? FontWeight.w700 : FontWeight.w500,
          color: playing ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Marks the scroll view that moves inside one mushaf page.
///
/// The page list is also vertical. Playback should only nudge this inner
/// view, so a highlighted line does not slide the whole page off the screen.
class MushafInnerScroll extends InheritedWidget {
  const MushafInnerScroll({super.key, required super.child});

  static bool wraps(ScrollableState scrollable) {
    return scrollable.context
            .findAncestorWidgetOfExactType<MushafInnerScroll>() !=
        null;
  }

  @override
  bool updateShouldNotify(covariant MushafInnerScroll oldWidget) => false;
}

class _KeepPlayingVisible extends StatefulWidget {
  const _KeepPlayingVisible({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepPlayingVisible> createState() => _KeepPlayingVisibleState();
}

class _KeepPlayingVisibleState extends State<_KeepPlayingVisible> {
  @override
  void initState() {
    super.initState();
    if (widget.active) _reveal();
  }

  @override
  void didUpdateWidget(covariant _KeepPlayingVisible oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scrollable = Scrollable.maybeOf(context);
      final object = context.findRenderObject();
      if (scrollable == null ||
          scrollable.position.axis != Axis.vertical ||
          object == null ||
          !MushafInnerScroll.wraps(scrollable)) {
        return;
      }
      scrollable.position.ensureVisible(
        object,
        alignment: 0.3,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
