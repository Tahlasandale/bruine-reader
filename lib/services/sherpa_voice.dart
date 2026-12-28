import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:piper_phonemize/piper_phonemize.dart' as pp;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../models/voice_catalog.dart';

/// Audio synthétisé par une voix téléchargée, prêt à jouer.
class SynthesizedAudio {
  const SynthesizedAudio({
    required this.samples,
    required this.sampleRate,
    required this.synthesisTime,
  });

  final Float32List samples;
  final int sampleRate;
  final Duration synthesisTime;

  Duration get duration => sampleRate <= 0
      ? Duration.zero
      : Duration(microseconds: (samples.length * 1000000 / sampleRate).round());

  double get rtf =>
      realTimeFactor(synthesisTime: synthesisTime, audioDuration: duration);

  /// WAV PCM16 mono en mémoire, pour just_audio.
  Uint8List toWavBytes() {
    final data = ByteData(44 + samples.length * 2);
    void writeString(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        data.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    final byteRate = sampleRate * 2;
    writeString(0, 'RIFF');
    data.setUint32(4, 36 + samples.length * 2, Endian.little);
    writeString(8, 'WAVE');
    writeString(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, byteRate, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    writeString(36, 'data');
    data.setUint32(40, samples.length * 2, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      data.setInt16(44 + i * 2, (clamped * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

/// Moteur sherpa-onnx dans un isolate dédié : la synthèse FFI est
/// synchrone et bloquerait l'UI, et le modèle (60 à 130 Mo) ne doit
/// être chargé qu'une fois. Les demandes sont sérialisées ; la
/// pré-génération de la phrase suivante passe par la même file.
///
/// Phonémisation : depuis sherpa-onnx v2, `dataDir` (espeak-ng-data)
/// est ignoré ; on phonémise en français avec piper_phonemize
/// (espeak-ng embarqué, GPL-3.0) et on passe les codepoints IPA à
/// `generateWithConfig`. Vaut pour Piper et pour Kokoro ff_siwis,
/// dont le support français n'est pas officiel côté sherpa-onnx.
class SherpaVoiceEngine {
  Isolate? _isolate;
  SendPort? _sendPort;
  final _pending = <int, Completer<SynthesizedAudio>>{};
  var _nextId = 0;
  String? _loadedVoiceId;
  Future<void>? _starting;

  bool get isLoaded => _sendPort != null;

  /// Charge (ou recharge) une voix depuis son dossier extrait.
  /// [espeakDataDir] vient de `extractEspeakNgData()` côté UI.
  Future<void> load({
    required CatalogVoice voice,
    required String voiceDirPath,
    required String espeakDataDir,
  }) async {
    if (_loadedVoiceId == voice.id && isLoaded) return;
    await dispose();
    _starting = _start(voice, voiceDirPath, espeakDataDir);
    await _starting;
    _loadedVoiceId = voice.id;
  }

  Future<void> _start(
    CatalogVoice voice,
    String voiceDirPath,
    String espeakDataDir,
  ) async {
    final ready = Completer<SendPort>();
    final receivePort = ReceivePort();
    receivePort.listen((message) {
      if (message is SendPort) {
        if (!ready.isCompleted) ready.complete(message);
        return;
      }
      if (message is Map) {
        final completer = _pending.remove(message['id']);
        if (completer == null) return;
        final error = message['error'];
        if (error != null) {
          completer.completeError(StateError('$error'));
        } else {
          completer.complete(
            SynthesizedAudio(
              samples: message['samples'] as Float32List,
              sampleRate: message['sampleRate'] as int,
              synthesisTime: Duration(
                microseconds: message['synthesisMicros'] as int,
              ),
            ),
          );
        }
      }
    });
    _isolate = await Isolate.spawn(_workerMain, {
      'replyTo': receivePort.sendPort,
      'engine': voice.engine.name,
      'dir': voiceDirPath,
      'modelFile': voice.modelFile,
      'speakerId': voice.speakerId,
      'espeakDataDir': espeakDataDir,
    });
    _sendPort = await ready.future.timeout(const Duration(seconds: 60));
  }

  /// Synthétise une phrase. [speed] : 1.0 = normale.
  Future<SynthesizedAudio> synthesize(String text, {double speed = 1.0}) {
    final sendPort = _sendPort;
    if (sendPort == null) {
      return Future.error(StateError('Aucune voix téléchargée chargée'));
    }
    final id = _nextId++;
    final completer = Completer<SynthesizedAudio>();
    _pending[id] = completer;
    sendPort.send({'id': id, 'text': text, 'speed': speed});
    return completer.future;
  }

  Future<void> dispose() async {
    _sendPort?.send({'shutdown': true});
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _sendPort = null;
    _loadedVoiceId = null;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Moteur voix arrêté'));
      }
    }
    _pending.clear();
  }
}

void _workerMain(Map<String, Object?> init) {
  final replyTo = init['replyTo'] as SendPort;
  sherpa.initBindings();
  pp.initBindings();
  pp.PiperPhonemize.initialize(init['espeakDataDir'] as String);

  final dir = init['dir'] as String;
  final engine = init['engine'] as String;
  final modelFile = init['modelFile'] as String;
  final speakerId = init['speakerId'] as int;

  final model = engine == 'kokoro'
      ? sherpa.OfflineTtsModelConfig(
          kokoro: sherpa.OfflineTtsKokoroModelConfig(
            model: '$dir/$modelFile',
            voices: '$dir/voices.bin',
            tokens: '$dir/tokens.txt',
            lang: 'fr',
          ),
          numThreads: 2,
        )
      : sherpa.OfflineTtsModelConfig(
          vits: sherpa.OfflineTtsVitsModelConfig(
            model: '$dir/$modelFile',
            tokens: '$dir/tokens.txt',
          ),
          numThreads: 2,
        );
  final tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(model: model));

  final receivePort = ReceivePort();
  replyTo.send(receivePort.sendPort);
  receivePort.listen((message) {
    if (message is! Map) return;
    if (message['shutdown'] == true) {
      tts.free();
      receivePort.close();
      return;
    }
    final id = message['id'] as int;
    try {
      final text = message['text'] as String;
      final speed = (message['speed'] as num).toDouble();
      final stopwatch = Stopwatch()..start();
      final phonemes = pp.PiperPhonemize.phonemize(text, voice: 'fr');
      final sentences = [
        for (final sentence in phonemes)
          if (sentence.isNotEmpty) sentence,
      ];
      final audio = sentences.isEmpty
          ? sherpa.GeneratedAudio(samples: Float32List(0), sampleRate: 0)
          : tts.generateWithConfig(
              text: '',
              config: sherpa.OfflineTtsGenerationConfig(
                sid: speakerId,
                speed: speed,
                phonemeCodepoints: sentences,
              ),
            );
      stopwatch.stop();
      replyTo.send({
        'id': id,
        'samples': audio.samples,
        'sampleRate': audio.sampleRate,
        'synthesisMicros': stopwatch.elapsedMicroseconds,
      });
    } catch (e) {
      replyTo.send({'id': id, 'error': '$e'});
    }
  });
}
