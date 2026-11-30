import 'package:flutter/material.dart';
import 'package:qcf_quran/qcf_quran.dart';

/// Full-width Madinah Mushaf surah opening cartouche.
class MadinahSurahHeader extends StatelessWidget {
  const MadinahSurahHeader({
    super.key,
    required this.surahNumber,
    this.accentColor,
    this.width,
    this.frameHeight,
  });

  final int surahNumber;
  final Color? accentColor;

  /// Outer width of the banner, including the small side inset.
  final double? width;

  /// Banner height. When omitted, the frame keeps its natural aspect.
  final double? frameHeight;

  static const inset = 4.0;
  static const aspect = 0.155;

  static double naturalHeight(double width) {
    final frameWidth = (width - inset * 2).clamp(0.0, double.infinity);
    return frameWidth * aspect;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    final headerWidth = width ?? MediaQuery.sizeOf(context).width;
    final frameWidth = (headerWidth - inset * 2).clamp(0.0, double.infinity);
    final natural = frameWidth * aspect;
    final height = frameHeight ?? natural;
    final heightScale = natural <= 0 ? 1.0 : (height / natural).clamp(0.65, 1.35);
    final nameSize = frameWidth * 0.075 * heightScale;

    return SizedBox(
      width: headerWidth,
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: inset),
        child: _SurahCartouche(
          surahNumber: surahNumber,
          accentColor: accent,
          frameWidth: frameWidth,
          frameHeight: height,
          nameFontSize: nameSize,
        ),
      ),
    );
  }
}

class _SurahCartouche extends StatelessWidget {
  const _SurahCartouche({
    required this.surahNumber,
    required this.accentColor,
    required this.frameWidth,
    required this.frameHeight,
    required this.nameFontSize,
  });

  final int surahNumber;
  final Color accentColor;
  final double frameWidth;
  final double frameHeight;
  final double nameFontSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: frameWidth,
      height: frameHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Image.asset(
            'assets/mainframe.png',
            package: 'qcf_quran',
            width: frameWidth,
            height: frameHeight,
            fit: BoxFit.fill,
            color: accentColor.withValues(alpha: 0.18),
            colorBlendMode: BlendMode.srcATop,
          ),
          Text(
            'surah${surahNumber.toString().padLeft(3, '0')}',
            textAlign: TextAlign.center,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontFamily: SurahFontHelper.fontFamily,
              package: 'qcf_quran',
              fontSize: nameFontSize,
              color: accentColor,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}
