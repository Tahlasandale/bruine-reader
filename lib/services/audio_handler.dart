import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';

import '../models/ambient_sound.dart';
import '../models/document.dart';
import 'sleep_timer.dart';

/// Handler unique : possède le TTS et les lecteurs d'ambiance.
/// play()/pause() agissent sur les deux ensemble, c'est la synchronisation
/// qui distingue Bruine du combo @Voice + Atmosphere. Voir SPEC.md.
class BruineAudioHandler extends BaseAudioHandler with SeekHandler {
  final FlutterTts _tts = FlutterTts();
  final Map<String, AudioPlayer> _ambientPlayers = {};
  final Map<String, double> _ambientVolumes = {};

  ReadingDocument? _document;
  ReadingPosition _position = const ReadingPosition(0, 0);
  bool _playing = false;

  /// Invalide les callbacks d'utterances annulées (pause, saut).
  int _generation = 0;

  final _positionController = StreamController<ReadingPosition>.broadcast();
  Stream<ReadingPosition> get positionStream => _positionController.stream;
  ReadingPosition get position => _position;
  ReadingDocument? get document => _document;
  bool get isPlaying => _playing;

  // --- Minuteur de sommeil ---

  /// Fondu des ambiances sur les dernières secondes avant l'arrêt.
  static const _fadeWindow = Duration(seconds: 10);

  late final SleepTimer _sleepTimer = SleepTimer(
    onExpire: _onSleepTimerExpire,
    onTick: _onSleepTimerTick,
  );

  Stream<Duration?> get sleepTimerStream => _sleepTimer.stream;
  Duration? get sleepTimerRemaining => _sleepTimer.remaining;

  /// Arme le minuteur ; null ou durée nulle = désactivé.
  void setSleepTimer(Duration? duration) {
    if (duration == null || duration <= Duration.zero) {
      _sleepTimer.cancel();
      _restoreAmbientVolumes();
    } else {
      _restoreAmbientVolumes();
      _sleepTimer.start(duration);
    }
  }

  void _onSleepTimerTick(Duration remaining) {
    if (remaining > _fadeWindow) return;
    final factor = remaining.inMilliseconds / _fadeWindow.inMilliseconds;
    for (final entry in _ambientPlayers.entries) {
      entry.value.setVolume(ambientVolume(entry.key) * factor);
    }
  }

  Future<void> _onSleepTimerExpire() async {
    // Arrêt net propre de la voix et des ambiances, comme pause().
    await pause();
    _restoreAmbientVolumes();
  }

  void _restoreAmbientVolumes() {
    for (final entry in _ambientPlayers.entries) {
      entry.value.setVolume(ambientVolume(entry.key));
    }
  }

  Future<void> init() async {
    await _tts.setLanguage('fr-FR');
    await _tts.setSpeechRate(0.5);
    await _tts.awaitSpeakCompletion(true);
    _tts.setCompletionHandler(_onUtteranceComplete);
    _broadcastState();
  }

  Future<void> loadDocument(
    ReadingDocument doc, {
    ReadingPosition start = const ReadingPosition(0, 0),
  }) async {
    _generation++;
    await _tts.stop();
    _document = doc;
    _position = start;
    _positionController.add(_position);
    mediaItem.add(
      MediaItem(
        id: doc.title,
        title: doc.title,
        artist: doc.author,
        album: doc.chapters.isEmpty
            ? null
            : doc.chapters[start.chapterIndex].title,
      ),
    );
    _broadcastState();
  }

  Sentence? get _currentSentence {
    final doc = _document;
    if (doc == null || doc.chapters.isEmpty) return null;
    final chapter = doc.chapters[_position.chapterIndex];
    if (chapter.sentences.isEmpty) return null;
    final i = _position.sentenceIndex.clamp(0, chapter.sentences.length - 1);
    return chapter.sentences[i];
  }

  @override
  Future<void> play() async {
    if (_document == null) return;
    _playing = true;
    _broadcastState();
    await _playAmbient();
    await _speakCurrent();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    _generation++;
    await _tts.stop();
    await _pauseAmbient();
    _broadcastState();
  }

  @override
  Future<void> stop() async {
    await pause();
    await super.stop();
  }

  Future<void> _speakCurrent() async {
    final sentence = _currentSentence;
    if (sentence == null || !_playing) return;
    final gen = ++_generation;
    _positionController.add(_position);
    await _tts.speak(sentence.text);
    // Avec awaitSpeakCompletion(true), speak() rend la main à la fin de
    // l'utterance ; le completion handler avance, sauf génération périmée.
    if (gen != _generation) return;
  }

  void _onUtteranceComplete() {
    if (!_playing) return;
    _advance(1, speak: true);
  }

  void _advance(int delta, {required bool speak}) {
    final doc = _document;
    if (doc == null) return;
    var chapter = _position.chapterIndex;
    var sentence = _position.sentenceIndex + delta;
    while (chapter >= 0 && chapter < doc.chapters.length) {
      final count = doc.chapters[chapter].sentences.length;
      if (sentence >= 0 && sentence < count) break;
      if (sentence >= count) {
        chapter++;
        sentence = 0;
      } else {
        chapter--;
        if (chapter >= 0) {
          sentence = doc.chapters[chapter].sentences.length - 1;
        }
      }
    }
    if (chapter < 0 || chapter >= doc.chapters.length) {
      // Fin (ou début) du document.
      pause();
      return;
    }
    _position = ReadingPosition(chapter, sentence);
    _positionController.add(_position);
    if (speak && _playing) _speakCurrent();
  }

  @override
  Future<void> skipToNext() async {
    _generation++;
    await _tts.stop();
    _advance(1, speak: _playing);
  }

  @override
  Future<void> skipToPrevious() async {
    _generation++;
    await _tts.stop();
    _advance(-1, speak: _playing);
  }

  /// Démarrer la lecture à une phrase précise (tap dans le texte, sommaire).
  Future<void> jumpTo(ReadingPosition target, {bool autoplay = true}) async {
    _generation++;
    await _tts.stop();
    _position = target;
    _positionController.add(_position);
    if (autoplay) {
      await play();
    } else if (_playing) {
      await _speakCurrent();
    }
  }

  Future<void> setSpeechRate(double rate) => _tts.setSpeechRate(rate);

  // --- Ambiance ---

  bool isAmbientActive(String soundId) => _ambientPlayers.containsKey(soundId);
  double ambientVolume(String soundId) => _ambientVolumes[soundId] ?? 0.5;

  /// Active/désactive une boucle. Lève si l'asset est absent, l'UI affiche.
  Future<void> setAmbient(AmbientSound sound, bool active) async {
    if (active) {
      if (_ambientPlayers.containsKey(sound.id)) return;
      final player = AudioPlayer();
      await player.setAsset(sound.assetPath);
      await player.setLoopMode(LoopMode.one);
      await player.setVolume(ambientVolume(sound.id));
      _ambientPlayers[sound.id] = player;
      if (_playing) await player.play();
    } else {
      final player = _ambientPlayers.remove(sound.id);
      await player?.stop();
      await player?.dispose();
    }
  }

  Future<void> setAmbientVolume(String soundId, double volume) async {
    _ambientVolumes[soundId] = volume;
    await _ambientPlayers[soundId]?.setVolume(volume);
  }

  Future<void> _playAmbient() async {
    for (final player in _ambientPlayers.values) {
      await player.play();
    }
  }

  Future<void> _pauseAmbient() async {
    for (final player in _ambientPlayers.values) {
      await player.pause();
    }
  }

  void _broadcastState() {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          if (_playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: AudioProcessingState.ready,
        playing: _playing,
      ),
    );
  }
}
