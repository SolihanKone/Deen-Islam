import 'package:deen_connect/core/constants/api_constants.dart';
import 'package:deen_connect/features/prayer/domain/prayer_method.dart';
import 'package:deen_connect/features/quran/domain/entities/piper_voice.dart';
import 'package:deen_connect/features/settings/domain/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppSettings _settings({
  String edition = QuranEditions.englishSahih,
  String voice = 'am_michael',
  String voiceEn = 'am_michael',
  String voiceFr = 'tom',
  String voiceUr = 'fasih',
}) {
  return AppSettings(
    themeMode: ThemeMode.system,
    localeCode: 'en',
    defaultTranslationId: edition,
    reciterId: 'mishary',
    quranFontScale: 1,
    translationFontScale: 0.85,
    showTranslation: true,
    prayerNotifications: false,
    prayerCalculationMethod: PrayerCalculationMethod.auto,
    prayerMadhab: PrayerMadhab.auto,
    prayerMethodAuto: true,
    prayerMadhabAuto: true,
    translationVoiceId: voice,
    voiceEn: voiceEn,
    voiceFr: voiceFr,
    voiceUr: voiceUr,
    arabicPlaybackSpeed: 1,
    repeatAyah: false,
    useGpsLocation: true,
    locationCityId: '',
    locationLabel: '',
    locationCountry: '',
    adhanSound: true,
  );
}

void main() {
  test('english voice change keeps the english translation', () {
    final next = _settings().withTranslationVoice('am_adam');
    expect(next.translationVoiceId, 'am_adam');
    expect(next.defaultTranslationId, QuranEditions.englishSahih);
    expect(next.voiceEn, 'am_adam');
    expect(next.voiceFr, 'tom');
  });

  test('a french voice switches the spoken translation to french', () {
    final next = _settings().withTranslationVoice('gilles');
    expect(next.translationVoiceId, 'gilles');
    expect(next.defaultTranslationId, QuranEditions.french);
    expect(next.voiceFr, 'gilles');
    expect(next.voiceEn, 'am_michael');
  });

  test(
    'switching the edition restores the voice last used for that language',
    () {
      final french = _settings()
          .withTranslationVoice('am_adam')
          .withTranslationVoice('gilles');
      final back = french.withTranslationEdition(QuranEditions.englishSahih);
      expect(back.translationVoiceId, 'am_adam');
      expect(back.defaultTranslationId, QuranEditions.englishSahih);
    },
  );

  test('stored english voice is kept when the language slots are missing', () {
    final loaded = AppSettings.fromMap({
      'translation': QuranEditions.englishSahih,
      'translation_voice': 'bm_george',
    });
    expect(loaded.translationVoiceId, 'bm_george');
    expect(loaded.voiceEn, 'bm_george');
    expect(loaded.voiceFr, PiperVoice.defaultForLanguage('fr').id);
  });

  test('playback resolves to the selected voice for the same language', () {
    final voice = PiperVoice.resolve(
      preferredId: 'am_adam',
      translationId: QuranEditions.englishSahih,
    );
    expect(voice.id, 'am_adam');
    expect(voice.speakerId, 5);
  });
}
