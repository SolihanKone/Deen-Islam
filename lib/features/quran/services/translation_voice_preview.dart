import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'piper_tts_client.dart';

/// Plays a translation-voice sample. First success is saved on disk.
class TranslationVoicePreview {
  TranslationVoicePreview({PiperTtsClient? piper})
    : _piper = piper ?? PiperTtsClient();

  final PiperTtsClient _piper;
  final AudioPlayer _player = AudioPlayer();
  var _token = 0;

  Future<bool> isCached(String voice) => _piper.hasPreview(voice);

  Future<bool> isModelReady(String voice) => _piper.isModelReady(voice);

  /// Downloads the model if needed, synthesizes, then plays.
  Future<void> play({required String voice, VoidCallback? onAudioReady}) async {
    final token = ++_token;
    await _player.stop();

    final file = await _piper.synthesizePreview(voice);
    if (token != _token) return;
    onAudioReady?.call();
    await _player.stop();
    if (token != _token) return;
    await _player.setAudioSource(AudioSource.file(file.path));
    if (token != _token) return;
    var armed = false;
    final done = _player.playerStateStream.firstWhere((s) {
      if (token != _token) return true;
      if (!armed) {
        if (s.processingState == ProcessingState.loading ||
            s.processingState == ProcessingState.buffering ||
            s.processingState == ProcessingState.ready ||
            s.playing) {
          armed = true;
        }
        return false;
      }
      return s.processingState == ProcessingState.completed;
    });
    await _player.play();
    await done;
  }

  Future<void> stop() async {
    _token++;
    await _player.stop();
  }

  Future<void> dispose() async {
    await stop();
    await _player.dispose();
    await _piper.dispose();
  }
}
