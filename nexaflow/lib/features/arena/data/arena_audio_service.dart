import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

class ArenaAudioService {
  ArenaAudioService() {
    _smgWav = _buildToneWav(
      startFreq: 420,
      endFreq: 110,
      durationSec: 0.085,
      wave: _WaveKind.square,
      gain: 0.24,
      noiseMix: 0.25,
    );
    _shotgunWav = _buildToneWav(
      startFreq: 190,
      endFreq: 52,
      durationSec: 0.17,
      wave: _WaveKind.saw,
      gain: 0.34,
      noiseMix: 0.45,
    );
    _sniperWav = _buildToneWav(
      startFreq: 760,
      endFreq: 90,
      durationSec: 0.20,
      wave: _WaveKind.saw,
      gain: 0.34,
      noiseMix: 0.35,
    );
    _hitWav = _buildToneWav(
      startFreq: 960,
      endFreq: 620,
      durationSec: 0.045,
      wave: _WaveKind.sine,
      gain: 0.22,
    );
    _killWav = _buildToneWav(
      startFreq: 520,
      endFreq: 980,
      durationSec: 0.16,
      wave: _WaveKind.triangle,
      gain: 0.28,
    );
    _pickupWav = _buildToneWav(
      startFreq: 660,
      endFreq: 1120,
      durationSec: 0.12,
      wave: _WaveKind.sine,
      gain: 0.24,
    );
    _reloadWav = _buildToneWav(
      startFreq: 280,
      endFreq: 440,
      durationSec: 0.09,
      wave: _WaveKind.triangle,
      gain: 0.20,
    );
    _airDropWav = _buildToneWav(
      startFreq: 440,
      endFreq: 880,
      durationSec: 0.25,
      wave: _WaveKind.triangle,
      gain: 0.26,
    );
  }

  final List<AudioPlayer> _pool = List.generate(4, (_) => AudioPlayer());
  int _poolIdx = 0;
  bool muted = false;

  late final Uint8List _smgWav;
  late final Uint8List _shotgunWav;
  late final Uint8List _sniperWav;
  late final Uint8List _hitWav;
  late final Uint8List _killWav;
  late final Uint8List _pickupWav;
  late final Uint8List _reloadWav;
  late final Uint8List _airDropWav;

  Future<void> _playBytes(Uint8List bytes, {double volume = 0.75}) async {
    if (muted) return;
    try {
      final p = _pool[_poolIdx % _pool.length];
      _poolIdx = (_poolIdx + 1) % _pool.length;
      await p.stop();
      await p.setVolume(volume);
      await p.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (_) {}
  }

  void playShot(int slot, {bool suppressed = false}) {
    if (slot == 1) {
      _playBytes(_shotgunWav, volume: 0.85);
    } else if (slot == 2) {
      _playBytes(_sniperWav, volume: suppressed ? 0.38 : 0.88);
    } else {
      _playBytes(_smgWav, volume: suppressed ? 0.34 : 0.68);
    }
  }

  void playHit({bool isKill = false}) {
    _playBytes(isKill ? _killWav : _hitWav, volume: isKill ? 0.85 : 0.62);
  }

  void playPickup() => _playBytes(_pickupWav, volume: 0.7);
  void playReload() => _playBytes(_reloadWav, volume: 0.6);
  void playAirDrop() => _playBytes(_airDropWav, volume: 0.75);

  Future<void> dispose() async {
    for (final p in _pool) {
      try {
        await p.dispose();
      } catch (_) {}
    }
  }

  static Uint8List _buildToneWav({
    required double startFreq,
    required double endFreq,
    required double durationSec,
    required _WaveKind wave,
    required double gain,
    double noiseMix = 0.0,
  }) {
    const sampleRate = 22050;
    final numSamples = (sampleRate * durationSec).round();
    final dataSize = numSamples * 2;
    final buf = ByteData(44 + dataSize);

    // RIFF WAV header
    void writeAscii(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        buf.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buf.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buf.setUint32(16, 16, Endian.little);
    buf.setUint16(20, 1, Endian.little); // PCM
    buf.setUint16(22, 1, Endian.little); // Mono
    buf.setUint32(24, sampleRate, Endian.little);
    buf.setUint32(28, sampleRate * 2, Endian.little);
    buf.setUint16(32, 2, Endian.little);
    buf.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    buf.setUint32(40, dataSize, Endian.little);

    final rng = math.Random(42);
    double phase = 0;
    for (int i = 0; i < numSamples; i++) {
      final t = i / numSamples;
      final freq = startFreq + (endFreq - startFreq) * t;
      phase += 2 * math.pi * freq / sampleRate;
      final env = math.pow(1.0 - t, 1.4).toDouble();

      double sig;
      switch (wave) {
        case _WaveKind.sine:
          sig = math.sin(phase);
        case _WaveKind.square:
          sig = math.sin(phase) >= 0 ? 1.0 : -1.0;
        case _WaveKind.triangle:
          sig = (2.0 / math.pi) * math.asin(math.sin(phase));
        case _WaveKind.saw:
          final norm = (phase / (2 * math.pi)) % 1.0;
          sig = 2.0 * norm - 1.0;
      }

      if (noiseMix > 0) {
        final n = rng.nextDouble() * 2.0 - 1.0;
        sig = sig * (1.0 - noiseMix) + n * noiseMix;
      }

      final sample = (sig * gain * env * 32767.0).round().clamp(-32767, 32767);
      buf.setInt16(44 + i * 2, sample, Endian.little);
    }

    return buf.buffer.asUint8List();
  }
}

enum _WaveKind { sine, square, triangle, saw }
