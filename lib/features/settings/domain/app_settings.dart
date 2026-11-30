import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../prayer/domain/prayer_method.dart';
import '../../quran/domain/arabic_playback_speed.dart';
import '../../quran/domain/entities/piper_voice.dart';

class AppSettings extends Equatable {
  const AppSettings({
    required this.themeMode,
    required this.localeCode,
    required this.defaultTranslationId,
    required this.reciterId,
    required this.quranFontScale,
    required this.translationFontScale,
    required this.showTranslation,
    required this.prayerNotifications,
    required this.prayerCalculationMethod,
    required this.prayerMadhab,
    required this.prayerMethodAuto,
    required this.prayerMadhabAuto,
    required this.translationVoiceId,
    required this.voiceEn,
    required this.voiceFr,
    required this.voiceUr,
    required this.arabicPlaybackSpeed,
    required this.repeatAyah,
    required this.useGpsLocation,
    required this.locationCityId,
    required this.locationLabel,
    required this.locationCountry,
    required this.adhanSound,
  });

  final ThemeMode themeMode;
  final String localeCode;
  final String defaultTranslationId;
  final String reciterId;
  final double quranFontScale;

  /// Size of ayah text in mushaf translation mode. Starts at the smallest step.
  final double translationFontScale;
  final bool showTranslation;
  final bool prayerNotifications;
  final PrayerCalculationMethod prayerCalculationMethod;
  final PrayerMadhab prayerMadhab;
  final bool prayerMethodAuto;
  final bool prayerMadhabAuto;
  final String translationVoiceId;

  /// Last chosen voice for each translation language.
  final String voiceEn;
  final String voiceFr;
  final String voiceUr;
  final double arabicPlaybackSpeed;
  final bool repeatAyah;
  final bool useGpsLocation;
  final String locationCityId;
  final String locationLabel;
  final String locationCountry;
  final bool adhanSound;

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? localeCode,
    String? defaultTranslationId,
    String? reciterId,
    double? quranFontScale,
    double? translationFontScale,
    bool? showTranslation,
    bool? prayerNotifications,
    PrayerCalculationMethod? prayerCalculationMethod,
    PrayerMadhab? prayerMadhab,
    bool? prayerMethodAuto,
    bool? prayerMadhabAuto,
    String? translationVoiceId,
    String? voiceEn,
    String? voiceFr,
    String? voiceUr,
    double? arabicPlaybackSpeed,
    bool? repeatAyah,
    bool? useGpsLocation,
    String? locationCityId,
    String? locationLabel,
    String? locationCountry,
    bool? adhanSound,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      localeCode: localeCode ?? this.localeCode,
      defaultTranslationId: defaultTranslationId ?? this.defaultTranslationId,
      reciterId: reciterId ?? this.reciterId,
      quranFontScale: quranFontScale ?? this.quranFontScale,
      translationFontScale: translationFontScale ?? this.translationFontScale,
      showTranslation: showTranslation ?? this.showTranslation,
      prayerNotifications: prayerNotifications ?? this.prayerNotifications,
      prayerCalculationMethod:
          prayerCalculationMethod ?? this.prayerCalculationMethod,
      prayerMadhab: prayerMadhab ?? this.prayerMadhab,
      prayerMethodAuto: prayerMethodAuto ?? this.prayerMethodAuto,
      prayerMadhabAuto: prayerMadhabAuto ?? this.prayerMadhabAuto,
      translationVoiceId: translationVoiceId ?? this.translationVoiceId,
      voiceEn: voiceEn ?? this.voiceEn,
      voiceFr: voiceFr ?? this.voiceFr,
      voiceUr: voiceUr ?? this.voiceUr,
      arabicPlaybackSpeed: arabicPlaybackSpeed ?? this.arabicPlaybackSpeed,
      repeatAyah: repeatAyah ?? this.repeatAyah,
      useGpsLocation: useGpsLocation ?? this.useGpsLocation,
      locationCityId: locationCityId ?? this.locationCityId,
      locationLabel: locationLabel ?? this.locationLabel,
      locationCountry: locationCountry ?? this.locationCountry,
      adhanSound: adhanSound ?? this.adhanSound,
    );
  }

  static AppSettings fromMap(Map<dynamic, dynamic> box) {
    ThemeMode mode = ThemeMode.system;
    final t = box['theme'] as String?;
    if (t == 'light') mode = ThemeMode.light;
    if (t == 'dark') mode = ThemeMode.dark;

    final voiceId =
        box['translation_voice'] as String? ??
        box['piper_tts_voice'] as String? ??
        box['gemini_tts_voice'] as String?;
    final active = PiperVoice.byId(PiperVoice.migrateStoredId(voiceId));
    String remembered(String language, String key) {
      final stored = box[key] as String?;
      if (stored != null &&
          PiperVoice.isValidId(stored) &&
          PiperVoice.byId(stored).language == language) {
        return stored;
      }
      if (active.language == language) return active.id;
      return PiperVoice.defaultForLanguage(language).id;
    }

    final voiceEn = remembered('en', 'translation_voice_en');
    final voiceFr = remembered('fr', 'translation_voice_fr');
    final voiceUr = remembered('ur', 'translation_voice_ur');
    final editionId =
        box['translation'] as String? ?? QuranEditions.englishSahih;
    final editionLang = PiperVoice.languageForEdition(editionId);
    final voiceForEdition = switch (editionLang) {
      'fr' => voiceFr,
      'ur' => voiceUr,
      _ => voiceEn,
    };

    return AppSettings(
      themeMode: mode,
      localeCode: box['locale'] as String? ?? 'en',
      defaultTranslationId: editionId,
      reciterId: box['reciter'] as String? ?? 'mishary',
      quranFontScale: (box['font_scale'] as num?)?.toDouble() ?? 1.0,
      translationFontScale:
          (box['translation_font_scale'] as num?)?.toDouble() ?? 0.85,
      showTranslation: box['show_translation'] as bool? ?? true,
      prayerNotifications: box['prayer_notifications'] as bool? ?? false,
      prayerCalculationMethod: PrayerCalculationMethod.parse(
        box['prayer_method'] as String?,
      ),
      prayerMadhab: PrayerMadhab.parse(box['prayer_madhab'] as String?),
      prayerMethodAuto:
          box['prayer_method_auto'] as bool? ??
          _defaultMethodAuto(box['prayer_method'] as String?),
      prayerMadhabAuto:
          box['prayer_madhab_auto'] as bool? ??
          ((box['prayer_madhab'] as String?) != 'hanafi'),
      translationVoiceId: voiceForEdition,
      voiceEn: voiceEn,
      voiceFr: voiceFr,
      voiceUr: voiceUr,
      arabicPlaybackSpeed: ArabicPlaybackSpeed.sanitize(
        (box['arabic_playback_speed'] as num?)?.toDouble(),
      ),
      repeatAyah: box['repeat_ayah'] as bool? ?? false,
      useGpsLocation: box['use_gps_location'] as bool? ?? true,
      locationCityId: box['location_city_id'] as String? ?? '',
      locationLabel: box['location_label'] as String? ?? '',
      locationCountry:
          box['location_country'] as String? ??
          countryFromLabel(box['location_label'] as String? ?? ''),
      adhanSound: box['adhan_sound'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
    'theme': themeMode == ThemeMode.dark
        ? 'dark'
        : themeMode == ThemeMode.light
        ? 'light'
        : 'system',
    'locale': localeCode,
    'translation': defaultTranslationId,
    'reciter': reciterId,
    'font_scale': quranFontScale,
    'translation_font_scale': translationFontScale,
    'show_translation': showTranslation,
    'prayer_notifications': prayerNotifications,
    'prayer_method': prayerCalculationMethod.name,
    'prayer_madhab': prayerMadhab.name,
    'prayer_method_auto': prayerMethodAuto,
    'prayer_madhab_auto': prayerMadhabAuto,
    'translation_voice': translationVoiceId,
    'translation_voice_en': voiceEn,
    'translation_voice_fr': voiceFr,
    'translation_voice_ur': voiceUr,
    'arabic_playback_speed': arabicPlaybackSpeed,
    'repeat_ayah': repeatAyah,
    'use_gps_location': useGpsLocation,
    'location_city_id': locationCityId,
    'location_label': locationLabel,
    'location_country': locationCountry,
    'adhan_sound': adhanSound,
  };

  @override
  List<Object?> get props => [
    themeMode,
    localeCode,
    defaultTranslationId,
    reciterId,
    quranFontScale,
    translationFontScale,
    showTranslation,
    prayerNotifications,
    prayerCalculationMethod,
    prayerMadhab,
    prayerMethodAuto,
    prayerMadhabAuto,
    translationVoiceId,
    voiceEn,
    voiceFr,
    voiceUr,
    arabicPlaybackSpeed,
    repeatAyah,
    useGpsLocation,
    locationCityId,
    locationLabel,
    locationCountry,
    adhanSound,
  ];

  String voiceForLanguage(String language) => switch (language) {
    'fr' => voiceFr,
    'ur' => voiceUr,
    _ => voiceEn,
  };

  /// Selects [voiceId] and, when that voice speaks another language, switches
  /// the translation edition so playback uses the voice that was tapped.
  AppSettings withTranslationVoice(String voiceId) {
    final voice = PiperVoice.byId(voiceId);
    final editionLang = PiperVoice.languageForEdition(defaultTranslationId);
    return copyWith(
      translationVoiceId: voice.id,
      defaultTranslationId: editionLang == voice.language
          ? defaultTranslationId
          : editionForVoiceLanguage(voice.language),
      voiceEn: voice.language == 'en' ? voice.id : voiceEn,
      voiceFr: voice.language == 'fr' ? voice.id : voiceFr,
      voiceUr: voice.language == 'ur' ? voice.id : voiceUr,
    );
  }

  /// Selects a translation edition and the voice last used for that language.
  AppSettings withTranslationEdition(String editionId) {
    final lang = PiperVoice.languageForEdition(editionId);
    final remembered = voiceForLanguage(lang);
    final voice = PiperVoice.byId(remembered).language == lang
        ? remembered
        : PiperVoice.defaultForLanguage(lang).id;
    return copyWith(defaultTranslationId: editionId, translationVoiceId: voice);
  }
}

String editionForVoiceLanguage(String language) => switch (language) {
  'fr' => QuranEditions.french,
  'ur' => QuranEditions.urdu,
  _ => QuranEditions.englishSahih,
};

String countryFromLabel(String label) {
  final i = label.lastIndexOf(',');
  if (i < 0) return '';
  return label.substring(i + 1).trim();
}

bool _defaultMethodAuto(String? stored) {
  return stored == null || stored == 'northAmerica' || stored == 'auto';
}
