import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:piper_phonemize/piper_phonemize.dart' as pp;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ambient_sound.dart';
import '../models/document.dart';
import '../models/voice_catalog.dart';
import 'app_settings.dart';
import 'library_store.dart';
import 'moodist_sounds.dart';
import 'sherpa_voice.dart';
import 'voice_models.dart';
import 'sleep_timer.dart';

/// Handler unique : possède le TTS et les lecteurs d'ambiance.
/// play()/pause() agissent sur les deux ensemble, c'est la synchronisation
/// qui distingue Bruine du combo @Voice + Atmosphere. Voir SPEC.md.
class BruineAudioHandler extends BaseAudioHandler with SeekHandler {
  final FlutterTts _tts = FlutterTts();

  // --- Voix téléchargée (sherpa-onnx) ---
  final VoiceModels voiceModels = VoiceModels();
  final SherpaVoiceEngine _sherpa = SherpaVoiceEngine();
  final AudioPlayer _voicePlayer = AudioPlayer();
  CatalogVoice? _downloadedVoice;
  bool get usingDownloadedVoice => _downloadedVoice != null;
  CatalogVoice? get downloadedVoice => _downloadedVoice;

  /// Phrase suivante pré-générée pendant la lecture de la courante.
  Future<SynthesizedAudio>? _pregenerated;
  String? _pregeneratedText;

  final Map<String, AudioPlayer> _ambientPlayers = {};
  final Map<String, double> _ambientVolumes = {};

  ReadingDocument? _document;
  ReadingPosition _position = const ReadingPosition(0, 0);
  bool _playing = false;

  /// Invalide les callbacks d'utterances annulées (pause, saut).
  int _generation = 0;

  final _positionController = StreamController<ReadingPosition>.broadcast();
  Stream<ReadingPosition> get positionStream => _positionController.stream;

  final LibraryStore _libraryStore = LibraryStore();

  /// Diffuse la position et la persiste dans la bibliothèque, pour
  /// reprendre exactement là après fermeture ou mise à jour de l'app.
  void _emitPosition() {
    _positionController.add(_position);
    final id = _document?.libraryId;
    if (id != null) {
      unawaited(_libraryStore.savePosition(id, _position).catchError((_) {}));
    }
  }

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

  /// Facteur du fondu du minuteur (1 hors fondu), combiné au volume
  /// global et aux volumes individuels du mixeur.
  double _fadeFactor = 1.0;

  void _onSleepTimerTick(Duration remaining) {
    if (remaining > _fadeWindow) return;
    _fadeFactor = remaining.inMilliseconds / _fadeWindow.inMilliseconds;
    _applyAmbientVolumes();
  }

  Future<void> _onSleepTimerExpire() async {
    // Arrêt net propre de la voix et des ambiances, comme pause().
    await pause();
    _restoreAmbientVolumes();
  }

  void _restoreAmbientVolumes() {
    _fadeFactor = 1.0;
    _applyAmbientVolumes();
  }

  /// Volume effectif d'une boucle : individuel × global × fondu minuteur.
  double _effectiveAmbientVolume(String soundId) =>
      ambientVolume(soundId) * _settings.globalVolume * _fadeFactor;

  void _applyAmbientVolumes() {
    for (final entry in _ambientPlayers.entries) {
      entry.value.setVolume(_effectiveAmbientVolume(entry.key));
    }
  }

  // --- Réglages ---

  final SettingsStore _settingsStore = SettingsStore();
  AppSettings _settings = const AppSettings();
  AppSettings get settings => _settings;

  /// Applique (et persiste) les réglages : volume/pitch/vitesse/voix TTS,
  /// volume global sur les ambiances sans toucher aux volumes du mixeur.
  Future<void> applySettings(AppSettings settings) async {
    _settings = settings;
    await _tts.setVolume(settings.globalVolume);
    await _tts.setPitch(settings.pitch);
    await _tts.setSpeechRate(settings.speechRate);
    await _applyVoice(settings);
    await _loadDownloadedVoice(settings);
    _voicePlayer.setVolume(settings.globalVolume);
    _applyAmbientVolumes();
    await _settingsStore.save(settings);
  }

  /// Charge la voix téléchargée sélectionnée si son modèle est
  /// présent ; sinon repli voix système (jamais d'écran bloqué).
  Future<void> _loadDownloadedVoice(AppSettings settings) async {
    final voice = catalogVoiceById(settings.downloadedVoiceId);
    if (voice == null || !await voiceModels.isDownloaded(voice)) {
      _downloadedVoice = null;
      return;
    }
    try {
      final dir = await voiceModels.voiceDir(voice);
      final espeakDir = await pp.extractEspeakNgData();
      await _sherpa.load(
        voice: voice,
        voiceDirPath: dir.path,
        espeakDataDir: espeakDir,
      );
      _downloadedVoice = voice;
    } catch (_) {
      _downloadedVoice = null;
    }
  }

  /// Synthèse directe par la voix téléchargée (échantillon, mesure
  /// RTF du catalogue). Null si aucune voix chargée ou échec.
  Future<SynthesizedAudio?> synthesizeDownloaded(String text) async {
    if (_downloadedVoice == null) return null;
    try {
      return await _sherpa.synthesize(text, speed: _settings.sherpaSpeed);
    } catch (_) {
      return null;
    }
  }

  /// Joue un audio synthétisé (échantillon catalogue) sur le lecteur
  /// voix, volume global appliqué.
  Future<void> playSynthesized(SynthesizedAudio audio) async {
    if (_playing) await pause();
    _generation++;
    await _voicePlayer.setFilePath(await _writeTempWav(audio));
    await _voicePlayer.setVolume(_settings.globalVolume);
    await _voicePlayer.play();
  }

  /// Voix système disponibles, françaises d'abord.
  Future<List<VoiceOption>> availableVoices() async {
    try {
      return VoiceOption.parseList(await _tts.getVoices);
    } catch (_) {
      return const [];
    }
  }

  /// Applique la voix choisie, ou la langue française par défaut.
  /// (Régression du 27 décembre 2026 : cette méthode s'appelait
  /// elle-même, init() ne rendait jamais la main, écran noir.)
  Future<void> _applyVoice(AppSettings settings) async {
    if (settings.voiceName != null) {
      await _tts.setVoice({
        'name': settings.voiceName!,
        'locale': settings.voiceLocale ?? 'fr-FR',
      });
    } else {
      await _tts.setLanguage('fr-FR');
    }
  }

  /// Échantillon pour tester voix/pitch/vitesse/volume. Avec [voice],
  /// écoute cette voix précise (phrase dans sa langue) sans la
  /// sélectionner : la voix réglée est restaurée ensuite.
  /// Met la lecture en pause d'abord si elle tournait.
  Future<void> speakSample({VoiceOption? voice}) async {
    if (voice == null && _downloadedVoice != null) {
      final audio = await synthesizeDownloaded(
        'Bonjour, ceci est un échantillon de la voix de Bruine, '
        'avec la pluie en fond.',
      );
      if (audio != null) {
        await playSynthesized(audio);
        return;
      }
    }
    if (_playing) await pause();
    _generation++;
    _pregenerated = null;
    _pregeneratedText = null;
    await _tts.stop();
    await _voicePlayer.stop();
    try {
      if (voice != null) {
        await _tts.setVoice({'name': voice.name, 'locale': voice.locale});
        await _tts.speak(voice.sampleText);
      } else {
        await _applyVoice(_settings);
        await _tts.speak(
          'Bonjour, ceci est un échantillon de la voix de Bruine, '
          'avec la pluie en fond.',
        );
      }
    } finally {
      await _applyVoice(_settings);
    }
  }

  /// Initialisation tolérante : chaque étape est bornée par un timeout
  /// et isolée, une restauration qui échoue ou pend ne doit jamais
  /// empêcher l'app de démarrer (écran noir du 27 décembre 2026).
  Future<void> init() async {
    Future<void> guard(Future<void> step) async {
      try {
        await step.timeout(const Duration(seconds: 5));
      } catch (_) {}
    }

    await guard(_tts.awaitSpeakCompletion(true));
    await guard(
      _settingsStore.load().then((settings) => applySettings(settings)),
    );
    await guard(_restoreAmbient());
    _tts.setCompletionHandler(_onUtteranceComplete);
    _broadcastState();
  }

  Future<void> loadDocument(
    ReadingDocument doc, {
    ReadingPosition start = const ReadingPosition(0, 0),
  }) async {
    _generation++;
    _pregenerated = null;
    _pregeneratedText = null;
    await _tts.stop();
    await _voicePlayer.stop();
    _document = doc;
    _position = start;
    _emitPosition();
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
    _pregenerated = null;
    _pregeneratedText = null;
    await _tts.stop();
    await _voicePlayer.stop();
    await _pauseAmbient();
    _broadcastState();
  }

  @override
  Future<void> stop() async {
    await pause();
    await super.stop();
  }

  Sentence? _sentenceAt(ReadingPosition pos) {
    final doc = _document;
    if (doc == null || pos.chapterIndex >= doc.chapters.length) return null;
    final chapter = doc.chapters[pos.chapterIndex];
    if (pos.sentenceIndex >= chapter.sentences.length) return null;
    return chapter.sentences[pos.sentenceIndex];
  }

  Future<void> _speakCurrent() async {
    final sentence = _currentSentence;
    if (sentence == null || !_playing) return;
    final gen = ++_generation;
    _emitPosition();
    if (_downloadedVoice != null) {
      await _speakCurrentDownloaded(sentence, gen);
      return;
    }
    await _tts.speak(sentence.text);
    // Avec awaitSpeakCompletion(true), speak() rend la main à la fin de
    // l'utterance ; le completion handler avance, sauf génération périmée.
    if (gen != _generation) return;
  }

  /// Lecture par la voix téléchargée : synthèse phrase par phrase,
  /// phrase suivante pré-générée pendant la lecture. Échec de
  /// synthèse = repli voix système pour la suite.
  Future<void> _speakCurrentDownloaded(Sentence sentence, int gen) async {
    SynthesizedAudio audio;
    try {
      if (_pregeneratedText == sentence.text && _pregenerated != null) {
        audio = await _pregenerated!;
      } else {
        audio = await _sherpa.synthesize(
          sentence.text,
          speed: _settings.sherpaSpeed,
        );
      }
    } catch (_) {
      _downloadedVoice = null;
      if (gen == _generation && _playing) await _tts.speak(sentence.text);
      return;
    }
    _pregenerated = null;
    _pregeneratedText = null;
    if (gen != _generation || !_playing) return;
    // Pré-génération de la phrase suivante pendant la lecture.
    final next = _sentenceAt(
      ReadingPosition(_position.chapterIndex, _position.sentenceIndex + 1),
    );
    if (next != null) {
      _pregeneratedText = next.text;
      _pregenerated = _sherpa
          .synthesize(next.text, speed: _settings.sherpaSpeed)
          .catchError((Object _) => throw StateError('pré-génération'));
    }
    await _voicePlayer.setFilePath(await _writeTempWav(audio));
    await _voicePlayer.setVolume(_settings.globalVolume);
    if (gen != _generation || !_playing) return;
    await _voicePlayer.play();
    await _voicePlayer.processingStateStream.firstWhere(
      (state) => state == ProcessingState.completed,
    );
    if (gen != _generation || !_playing) return;
    _advance(1, speak: true);
  }

  /// WAV temporaire pour just_audio (évite l'API expérimentale
  /// StreamAudioSource). Un seul fichier, écrasé à chaque phrase.
  Future<String> _writeTempWav(SynthesizedAudio audio) async {
    final file = File('${Directory.systemTemp.path}/bruine_voice_sentence.wav');
    await file.writeAsBytes(audio.toWavBytes(), flush: true);
    return file.path;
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
    _emitPosition();
    if (speak && _playing) _speakCurrent();
  }

  @override
  Future<void> skipToNext() async {
    _generation++;
    _pregenerated = null;
    _pregeneratedText = null;
    await _tts.stop();
    await _voicePlayer.stop();
    _advance(1, speak: _playing);
  }

  @override
  Future<void> skipToPrevious() async {
    _generation++;
    _pregenerated = null;
    _pregeneratedText = null;
    await _tts.stop();
    await _voicePlayer.stop();
    _advance(-1, speak: _playing);
  }

  /// Démarrer la lecture à une phrase précise (tap dans le texte, sommaire).
  Future<void> jumpTo(ReadingPosition target, {bool autoplay = true}) async {
    _generation++;
    _pregenerated = null;
    _pregeneratedText = null;
    await _tts.stop();
    await _voicePlayer.stop();
    _position = target;
    _emitPosition();
    if (autoplay) {
      await play();
    } else if (_playing) {
      await _speakCurrent();
    }
  }

  Future<void> setSpeechRate(double rate) =>
      applySettings(_settings.copyWith(speechRate: rate));

  // --- Ambiance ---

  // --- Persistance de l'ambiance (survit aux mises à jour) ---

  static const _ambientActiveKey = 'bruine.ambient.active';
  static const _ambientVolumesKey = 'bruine.ambient.volumes';

  Future<void> _persistAmbient() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _ambientActiveKey,
        _ambientPlayers.keys.toList(),
      );
      await prefs.setString(_ambientVolumesKey, jsonEncode(_ambientVolumes));
    } catch (_) {}
  }

  Future<void> _restoreAmbient() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final volumes = prefs.get(_ambientVolumesKey);
      if (volumes is String) {
        final decoded = jsonDecode(volumes);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k is String && v is num) {
              _ambientVolumes[k] = v.toDouble().clamp(0.0, 1.0);
            }
          });
        }
      }
      final active = prefs.get(_ambientActiveKey);
      if (active is List) {
        for (final sound in ambientCatalog) {
          if (active.contains(sound.id)) {
            try {
              await setAmbient(sound, true);
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  bool isAmbientActive(String soundId) => _ambientPlayers.containsKey(soundId);
  double ambientVolume(String soundId) => _ambientVolumes[soundId] ?? 0.5;

  final MoodistSounds moodist = MoodistSounds();

  /// Télécharge les boucles Moodist manquantes, puis recharge les sons
  /// actifs pour basculer sur les vrais fichiers sans couper la lecture.
  Future<MoodistDownloadResult> downloadMoodist({
    void Function(int done, int total, String label)? onProgress,
  }) async {
    final result = await moodist.downloadAll(onProgress: onProgress);
    if (result.downloaded > 0) {
      for (final sound in ambientCatalog) {
        if (!_ambientPlayers.containsKey(sound.id)) continue;
        final player = _ambientPlayers[sound.id]!;
        final wasPlaying = player.playing;
        await _loadAmbientSource(player, sound);
        await player.setVolume(_effectiveAmbientVolume(sound.id));
        if (wasPlaying) await player.play();
      }
    }
    return result;
  }

  /// Source d'une boucle : fichier Moodist téléchargé si présent,
  /// sinon boucle générée embarquée (repli hors ligne).
  Future<void> _loadAmbientSource(
    AudioPlayer player,
    AmbientSound sound,
  ) async {
    final cached = await moodist.cachedFile(sound);
    if (cached != null) {
      await player.setFilePath(cached.path);
    } else {
      await player.setAsset(sound.assetPath);
    }
    await player.setLoopMode(LoopMode.one);
  }

  /// Active/désactive une boucle. Lève si l'asset est absent, l'UI affiche.
  Future<void> setAmbient(AmbientSound sound, bool active) async {
    if (active) {
      if (_ambientPlayers.containsKey(sound.id)) return;
      final player = AudioPlayer();
      await _loadAmbientSource(player, sound);
      await player.setVolume(_effectiveAmbientVolume(sound.id));
      _ambientPlayers[sound.id] = player;
      await _persistAmbient();
      if (_playing) await player.play();
    } else {
      final player = _ambientPlayers.remove(sound.id);
      await _persistAmbient();
      await player?.stop();
      await player?.dispose();
    }
  }

  Future<void> setAmbientVolume(String soundId, double volume) async {
    _ambientVolumes[soundId] = volume;
    await _persistAmbient();
    await _ambientPlayers[soundId]?.setVolume(_effectiveAmbientVolume(soundId));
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
