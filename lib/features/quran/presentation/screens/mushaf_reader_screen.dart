import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qcf_quran/qcf_quran.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../data/mushaf_layout_repository.dart';
import '../../domain/models/mushaf_page_model.dart';
import '../../domain/mushaf_navigation.dart';
import '../providers/quran_player_provider.dart';
import '../providers/quran_prefs_provider.dart';
import '../widgets/madinah_mushaf_page_renderer.dart';
import '../widgets/mushaf_audio_bar.dart';
import '../widgets/mushaf_go_to_sheet.dart';
import '../widgets/mushaf_translation_view.dart';
import '../widgets/mushaf_zoom_view.dart';
import '../widgets/quran_nav_bar.dart';
import '../../domain/mushaf_reading_index.dart';
import '../../domain/mushaf_translation.dart';

/// Faithful Madinah Mushaf — 604 pages, scrolled vertically and filled to the screen.
class MushafReaderScreen extends ConsumerStatefulWidget {
  const MushafReaderScreen({
    super.key,
    this.initialPage,
    this.autoPlayAudio = false,
    this.continueAudioPages = false,
  });

  final int? initialPage;
  final bool autoPlayAudio;
  final bool continueAudioPages;

  @override
  ConsumerState<MushafReaderScreen> createState() => _MushafReaderScreenState();
}

class _MushafReaderScreenState extends ConsumerState<MushafReaderScreen>
    with WidgetsBindingObserver {
  static const _pageNumberBand = 36.0;

  ScrollController? _pageScroll;
  double _itemExtent = 0;
  final ItemScrollController _readScroll = ItemScrollController();
  final ItemPositionsListener _readPositions = ItemPositionsListener.create();
  int? _lastSyncedBlock;
  var _showingTranslation = false;

  late int _currentPage;
  int? _lastSyncedPage;
  bool _didInitialJump = false;
  Timer? _saveDebounce;
  Timer? _syncingScrollTimer;
  Timer? _followBackTimer;
  var _syncingScroll = false;
  var _userDetached = false;
  var _zoomScale = 1.0;

  static const _followBackDelay = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readPositions.itemPositions.addListener(_onReadPositions);
    _currentPage = (widget.initialPage ?? 1).clamp(
      MushafNavigation.startPage,
      MushafPageModel.totalPages,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(mushafLayoutRepositoryProvider).preloadPages([
        _currentPage,
        _currentPage + 1,
        _currentPage + 2,
      ]);
      if (widget.autoPlayAudio) {
        _startListening(continuePages: widget.continueAudioPages);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveDebounce?.cancel();
    _syncingScrollTimer?.cancel();
    _followBackTimer?.cancel();
    _pageScroll?.removeListener(_onScroll);
    _pageScroll?.dispose();
    _readPositions.itemPositions.removeListener(_onReadPositions);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _forceFollowPlaying();
    }
  }

  void _beginSyncingScroll() {
    _syncingScroll = true;
    _syncingScrollTimer?.cancel();
    _syncingScrollTimer = Timer(const Duration(milliseconds: 450), () {
      _syncingScroll = false;
    });
  }

  void _scheduleFollowBack() {
    _userDetached = true;
    _followBackTimer?.cancel();
    _followBackTimer = Timer(_followBackDelay, () {
      if (!mounted) return;
      _forceFollowPlaying();
    });
  }

  void _forceFollowPlaying() {
    _followBackTimer?.cancel();
    _userDetached = false;
    final player = ref.read(quranPlayerProvider);
    if (player.isMushafPlayback) {
      _syncScrollFromPlayer(player);
    }
  }

  ScrollController _ensureController(double extent) {
    final existing = _pageScroll;
    if (existing != null) return existing;
    final controller = ScrollController(
      initialScrollOffset: (_currentPage - 1) * extent,
    )..addListener(_onScroll);
    _pageScroll = controller;
    _itemExtent = extent;
    return controller;
  }

  void _applyExtent(double extent) {
    if (extent <= 0 || _pageScroll == null) return;
    final previous = _itemExtent;
    _itemExtent = extent;
    final controller = _pageScroll!;
    if (previous <= 0 || (previous - extent).abs() < 0.5) return;
    if (!controller.hasClients) return;
    final offset = (_currentPage - 1) * extent;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients) return;
      _beginSyncingScroll();
      final max = controller.position.maxScrollExtent;
      controller.jumpTo(offset.clamp(0.0, max));
    });
  }

  void _onScroll() {
    final controller = _pageScroll;
    if (_syncingScroll ||
        controller == null ||
        !controller.hasClients ||
        _itemExtent <= 0) {
      return;
    }
    final page = (controller.offset / _itemExtent).round().clamp(
      0,
      MushafPageModel.totalPages - 1,
    );
    final pageNumber = page + 1;
    if (pageNumber == _currentPage) return;
    setState(() => _currentPage = pageNumber);
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), () {
      ref.read(quranPrefsProvider.notifier).saveLastMushafPage(pageNumber);
    });
    ref.read(mushafLayoutRepositoryProvider).preloadPages([
      pageNumber - 1,
      pageNumber + 1,
      pageNumber + 2,
    ]);
  }

  void _setZoom(double scale) {
    final next = scale.clamp(1.0, 4.0);
    if ((next - _zoomScale).abs() < 0.001) return;
    setState(() => _zoomScale = next);
  }

  int? _playingPageOf(QuranPlayerState player) {
    final item = player.currentMushafItem;
    if (item != null) return pageForMushafPlaybackItem(item);
    return player.mushafPage;
  }

  void _goToPage(int page, {bool animate = true}) {
    if (ref.read(settingsProvider).showTranslation) {
      _scrollToBlock(mushafReadingIndex().indexForPage(page), animate: animate);
      return;
    }
    final index = page.clamp(1, MushafPageModel.totalPages) - 1;
    final controller = _pageScroll;
    if (controller == null || !controller.hasClients || _itemExtent <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _goToPage(page, animate: animate);
      });
      return;
    }
    final offset = index * _itemExtent;
    _beginSyncingScroll();
    if (_zoomScale > 1.01) {
      _zoomScale = 1;
    }
    if (animate) {
      controller.animateTo(
        offset,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      final max = controller.position.maxScrollExtent;
      controller.jumpTo(offset.clamp(0.0, max));
    }
    if (_currentPage != page) {
      setState(() => _currentPage = page);
    }
    _lastSyncedPage = page;
    ref.read(quranPrefsProvider.notifier).saveLastMushafPage(page);
  }

  Future<void> _openGoTo() async {
    final page = await showMushafGoToSheet(context, currentPage: _currentPage);
    if (page != null && mounted) _goToPage(page);
  }

  void _startListening({bool continuePages = true}) {
    _followBackTimer?.cancel();
    _userDetached = false;
    _lastSyncedPage = null;
    ref
        .read(quranPlayerProvider.notifier)
        .playMushafPage(_currentPage, continuePages: continuePages);
  }

  void _syncScrollFromPlayer(QuranPlayerState next) {
    if (!next.isMushafPlayback) return;
    if (_userDetached) return;
    if (ref.read(settingsProvider).showTranslation) {
      _syncTranslationScroll(next);
      return;
    }

    final item = next.currentMushafItem;
    final targetPage = item != null
        ? pageForMushafPlaybackItem(item)
        : next.mushafPage;
    if (targetPage == null) return;
    if (targetPage == _lastSyncedPage && targetPage == _currentPage) return;

    _lastSyncedPage = targetPage;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userDetached) return;
      _goToPage(targetPage, animate: true);
    });
  }

  void _syncTranslationScroll(QuranPlayerState next) {
    final index = mushafReadingIndex();
    final item = next.currentMushafItem;
    final page = item != null
        ? pageForMushafPlaybackItem(item)
        : next.mushafPage;
    final block = item == null
        ? (page == null ? null : index.indexForPage(page))
        : (index.indexForItem(item) ??
              (page == null ? null : index.indexForPage(page)));
    if (block == null || block == _lastSyncedBlock) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userDetached) return;
      if (!ref.read(settingsProvider).showTranslation) return;
      _scrollToBlock(block, alignment: 0.12);
    });
  }

  void _scrollToBlock(
    int block, {
    bool animate = true,
    double alignment = 0,
    bool allowRetry = true,
  }) {
    if (!ref.read(settingsProvider).showTranslation) return;
    final index = mushafReadingIndex();
    if (block < 0 || block >= index.blocks.length) return;
    if (!_readScroll.isAttached) {
      if (!allowRetry) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _scrollToBlock(
          block,
          animate: animate,
          alignment: alignment,
          allowRetry: false,
        );
      });
      return;
    }
    _beginSyncingScroll();
    _lastSyncedBlock = block;
    final page = index.blocks[block].page;
    if (animate) {
      _readScroll.scrollTo(
        index: block,
        alignment: alignment,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _readScroll.jumpTo(index: block, alignment: alignment);
    }
    if (_currentPage != page) {
      setState(() => _currentPage = page);
    }
    _lastSyncedPage = page;
    ref.read(quranPrefsProvider.notifier).saveLastMushafPage(page);
  }

  void _onReadPositions() {
    if (_syncingScroll || !ref.read(settingsProvider).showTranslation) return;
    final positions = _readPositions.itemPositions.value;
    if (positions.isEmpty) return;
    ItemPosition? top;
    for (final position in positions) {
      if (position.itemTrailingEdge <= 0.02) continue;
      if (top == null || position.itemLeadingEdge < top.itemLeadingEdge) {
        top = position;
      }
    }
    top ??= positions.reduce(
      (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
    );
    final blocks = mushafReadingIndex().blocks;
    if (top.index < 0 || top.index >= blocks.length) return;
    final page = blocks[top.index].page;
    if (page == _currentPage) return;
    setState(() => _currentPage = page);
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), () {
      ref.read(quranPrefsProvider.notifier).saveLastMushafPage(page);
    });
    ref.read(mushafLayoutRepositoryProvider).preloadPages([
      page - 1,
      page + 1,
      page + 2,
    ]);
  }

  int _translationStartIndex() {
    final index = mushafReadingIndex();
    final player = ref.read(quranPlayerProvider);
    if (player.isMushafPlayback) {
      final item = player.currentMushafItem;
      final block = item == null ? null : index.indexForItem(item);
      if (block != null) return block;
    }
    return index.indexForPage(_currentPage);
  }

  void _onPlaybackItemTap(MushafPlaybackItem item) {
    _followBackTimer?.cancel();
    _userDetached = false;
    final continuePages = ref.read(quranPlayerProvider).mushafContinuePages;
    ref
        .read(quranPlayerProvider.notifier)
        .playMushafFromItem(item, continuePages: continuePages);
  }

  QcfThemeData _qcfTheme(BuildContext context, QuranPlayerState player) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return QcfThemeData(
      pageBackgroundColor: isDark ? AppTheme.night : const Color(0xFFFDFBF7),
      verseTextColor: scheme.onSurface,
      basmalaColor: scheme.primary,
      headerTextColor: scheme.primary,
      verseNumberColor: scheme.primary,
      showHeader: false,
      showBasmala: true,
      horizontalPadding: kMushafHorizontalPadding,
      verseBackgroundColor: (surah, verse) {
        if (!player.isMushafPlayback) return null;
        final current = player.currentMushafItem;
        if (current == null || current.isBismillah) return null;
        if (current.surah == surah && current.ayah == verse) {
          return scheme.primary.withValues(alpha: 0.22);
        }
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(quranPlayerProvider.select((s) => s.followKey));
    final player = ref.read(quranPlayerProvider);
    final ctrl = ref.read(quranPlayerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final audioVisible = player.isMushafPlayback;
    final pageBg = Theme.of(context).brightness == Brightness.dark
        ? AppTheme.night
        : const Color(0xFFFDFBF7);
    final theme = _qcfTheme(context, player);

    if (!_didInitialJump) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _didInitialJump) return;
        _didInitialJump = true;
        final playing = ref.read(quranPlayerProvider);
        if (!playing.isMushafPlayback) return;
        final followPage = _playingPageOf(playing);
        if (followPage != null && followPage != _currentPage) {
          _goToPage(followPage, animate: false);
        }
      });
    }

    ref.listen(quranPlayerProvider, (prev, next) {
      if (prev?.followKey == next.followKey) return;
      if (!next.isMushafPlayback) {
        _lastSyncedPage = null;
        _followBackTimer?.cancel();
        _userDetached = false;
        return;
      }
      if (_userDetached) return;
      _syncScrollFromPlayer(next);
    });

    final pageModelAsync = ref.watch(mushafPageModelProvider(_currentPage));
    final surahName = pageModelAsync.maybeWhen(
      data: (p) => getSurahNameArabic(p.primarySurah),
      orElse: () => MushafNavigation.surahNameArabicForPage(_currentPage),
    );
    final juz = pageModelAsync.maybeWhen(
      data: (p) => p.juz,
      orElse: () => MushafNavigation.juzForPage(_currentPage),
    );

    final t = AppStrings.of(context);
    final showTranslation = settings.showTranslation;
    if (showTranslation != _showingTranslation) {
      _showingTranslation = showTranslation;
      _lastSyncedBlock = null;
      _lastSyncedPage = null;
      if (!showTranslation) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _goToPage(_currentPage, animate: false);
        });
      }
    }

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              t.juzPageTitle(juz, _currentPage, MushafPageModel.totalPages),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              surahName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.arabicText(
                context,
                fontSize: 16,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.text_increase_rounded),
            onPressed: () {
              if (settings.showTranslation) {
                ref
                    .read(settingsProvider.notifier)
                    .setTranslationFontScale(
                      settings.translationFontScale + 0.1,
                    );
              } else {
                _setZoom(_zoomScale + 0.25);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.text_decrease_rounded),
            onPressed: () {
              if (settings.showTranslation) {
                ref
                    .read(settingsProvider.notifier)
                    .setTranslationFontScale(
                      settings.translationFontScale - 0.1,
                    );
              } else {
                _setZoom(_zoomScale - 0.25);
              }
            },
          ),
        ],
      ),
      body: showTranslation
          ? NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (_syncingScroll ||
                    notification.direction == ScrollDirection.idle) {
                  return false;
                }
                final playing = ref.read(quranPlayerProvider);
                if (playing.isMushafPlayback && playing.hasActiveTrack) {
                  _scheduleFollowBack();
                }
                return false;
              },
              child: MushafTranslationView(
                key: const ValueKey('mushaf-translation'),
                controller: _readScroll,
                positions: _readPositions,
                initialIndex: _translationStartIndex(),
                fontScale: settings.translationFontScale,
                translation: MushafTranslation.fromEditionId(
                  settings.defaultTranslationId,
                ),
                accentColor: scheme.primary,
                playingItem: player.isMushafPlayback
                    ? player.currentMushafItem
                    : null,
                onPlaybackItemTap: audioVisible ? _onPlaybackItemTap : null,
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final extent = constraints.maxHeight;
                if (extent <= 0) return const SizedBox.shrink();
                final controller = _ensureController(extent);
                _applyExtent(extent);
                return NotificationListener<UserScrollNotification>(
                  onNotification: (notification) {
                    if (_syncingScroll ||
                        notification.direction == ScrollDirection.idle) {
                      return false;
                    }
                    final playing = ref.read(quranPlayerProvider);
                    if (playing.isMushafPlayback && playing.hasActiveTrack) {
                      _scheduleFollowBack();
                    }
                    return false;
                  },
                  child: ListView.builder(
                    controller: controller,
                    itemExtent: extent,
                    physics: _zoomScale > 1.02
                        ? const NeverScrollableScrollPhysics()
                        : const AlwaysScrollableScrollPhysics(),
                    itemCount: MushafPageModel.totalPages,
                    itemBuilder: (context, index) {
                      final pageNumber = index + 1;
                      final asyncPage = ref.watch(
                        mushafPageModelProvider(pageNumber),
                      );
                      final isPlayingPage =
                          player.isMushafPlayback &&
                          player.mushafPage == pageNumber;
                      final currentItem = player.isMushafPlayback
                          ? player.currentMushafItem
                          : null;

                      return RepaintBoundary(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: pageBg,
                            border: pageNumber == 1
                                ? null
                                : Border(
                                    top: BorderSide(
                                      color: scheme.outlineVariant.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                          ),
                          child: asyncPage.when(
                            data: (page) {
                              return MushafZoomView(
                                scale: pageNumber == _currentPage
                                    ? _zoomScale
                                    : 1,
                                onScale: pageNumber == _currentPage
                                    ? _setZoom
                                    : (_) {},
                                builder: (context, scale) {
                                  return Column(
                                    children: [
                                      Expanded(
                                        child: LayoutBuilder(
                                          builder: (context, lineConstraints) {
                                            final lines =
                                                MadinahMushafPageRenderer(
                                                  page: page,
                                                  height:
                                                      lineConstraints.maxHeight,
                                                  pageFitScale: 1,
                                                  fontScale:
                                                      settings.quranFontScale,
                                                  theme: theme,
                                                  accentColor: scheme.primary,
                                                  playingItem: isPlayingPage
                                                      ? currentItem
                                                      : null,
                                                  onPlaybackItemTap:
                                                      audioVisible
                                                      ? _onPlaybackItemTap
                                                      : null,
                                                );
                                            return lines;
                                          },
                                        ),
                                      ),
                                      SizedBox(
                                        height: _pageNumberBand * scale,
                                        child: Center(
                                          child: Text(
                                            mushafArabicIndic(pageNumber),
                                            textDirection: TextDirection.ltr,
                                            textScaler: TextScaler.noScaling,
                                            style: TextStyle(
                                              color: scheme.primary,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 16 * scale,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                            loading: () => const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            error: (e, _) => Center(
                              child: Text(t.pageFailedToLoad(pageNumber)),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (audioVisible) const MushafAudioBar(embedded: true),
          QuranNavBar(
            playing:
                audioVisible && (player.playing || player.isPlayingTranslation),
            translationOn: settings.showTranslation,
            onPlay: () {
              if (audioVisible) {
                ctrl.togglePlayPause();
              } else {
                _startListening();
              }
            },
            onSearch: _openGoTo,
            onToggleTranslation: () async {
              final next = !settings.showTranslation;
              final keepPlaying = ref
                  .read(quranPlayerProvider)
                  .isMushafPlayback;
              await ref
                  .read(settingsProvider.notifier)
                  .setShowTranslation(next);
              if (keepPlaying) {
                _userDetached = false;
                await ctrl.continueMushafWithCurrentSettings();
                if (mounted) _forceFollowPlaying();
              }
            },
          ),
        ],
      ),
    );
  }
}
