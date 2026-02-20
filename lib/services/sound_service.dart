import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlaying = false;

  bool get isPlaying => _isPlaying;

  /// Play the alert sound (loops until stopped)
  Future<void> playAlertSound() async {
    try {
      if (_isPlaying) return;
      _isPlaying = true;

      // Set to loop so it keeps alerting until manually or auto stopped
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.play(AssetSource('sounds/sound_alert.mp3'));

      // Listen for completion (in case loop mode isn't supported)
      _audioPlayer.onPlayerComplete.listen((_) {
        _isPlaying = false;
      });
    } catch (e) {
      debugPrint('Error playing sound: $e');
      _isPlaying = false;
      // Notification itself will play a default sound as fallback
    }
  }

  /// Stop the alert sound — called automatically when user exits radius
  /// or manually from UI
  Future<void> stopSound() async {
    try {
      await _audioPlayer.stop();
      await _audioPlayer.setReleaseMode(ReleaseMode.release);
      _isPlaying = false;
    } catch (e) {
      debugPrint('Error stopping sound: $e');
    }
  }

  /// Dispose resources
  void dispose() {
    _audioPlayer.dispose();
  }
}
