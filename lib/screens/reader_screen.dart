import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models/document.dart';
import '../services/auto_scroll.dart';
import 'mixer_screen.dart';
import 'settings_screen.dart';
import 'sleep_timer_sheet.dart';

class ReaderScreen extends StatefulWidget {
  final ReadingDocument document;
  const ReaderScreen({super.key, required this.document});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  static const _policy = AutoScrollPolicy();

  final _scrollController = ScrollController();
  final _listKey = GlobalKey();
  final Map<int, GlobalKey> _sentenceKeys = {};
  int _keysChapter = -1;

  /// Auto-scroll actif ; suspendu dès que l'utilisateur défile lui-même,
  /// réactivé par « Revenir à la lecture » ou un tap sur une phrase.
  bool _autoScroll = true;
  bool _programmaticScroll = false;
  ReadingPosition? _lastHandledPosition;
  bool _initialScrollDone = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(int chapter, int sentence) {
    if (_keysChapter != chapter) {
      _sentenceKeys.clear();
      _keysChapter = chapter;
    }
    return _sentenceKeys.putIfAbsent(sentence, () => GlobalKey());
  }

  void _maybeAutoScroll(ReadingPosition pos, {bool force = false}) {
    if (!_autoScroll && !force) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final chapter = widget.document.chapters[pos.chapterIndex];
      final itemContext = _sentenceKeys[pos.sentenceIndex]?.currentContext;
      final listContext = _listKey.currentContext;
      if (itemContext == null || listContext == null) {
        // Phrase pas encore construite (saut lointain, reprise) :
        // estimation proportionnelle, puis affinage une fois rendue.
        final target = _policy.estimatedOffset(
          index: pos.sentenceIndex,
          itemCount: chapter.sentences.length,
          maxScrollExtent: _scrollController.position.maxScrollExtent,
        );
        _animateTo(target, thenRefine: pos);
        return;
      }
      final itemBox = itemContext.findRenderObject() as RenderBox?;
      final listBox = listContext.findRenderObject() as RenderBox?;
      if (itemBox == null || listBox == null || !itemBox.hasSize) return;
      final itemTop =
          itemBox.localToGlobal(Offset.zero).dy -
          listBox.localToGlobal(Offset.zero).dy;
      final delta = _policy.scrollDelta(
        itemTop: itemTop,
        itemHeight: itemBox.size.height,
        viewportHeight: listBox.size.height,
        force: force,
      );
      if (delta == null) return;
      _animateTo(_scrollController.offset + delta);
    });
  }

  void _animateTo(double target, {ReadingPosition? thenRefine}) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final clamped = target.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((clamped - _scrollController.offset).abs() < 2) {
      if (thenRefine != null) _maybeAutoScroll(thenRefine, force: true);
      return;
    }
    _programmaticScroll = true;
    _scrollController
        .animateTo(
          clamped,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        )
        .whenComplete(() {
          _programmaticScroll = false;
          if (thenRefine != null && mounted) {
            _maybeAutoScroll(thenRefine, force: true);
          }
        });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is UserScrollNotification && !_programmaticScroll) {
      if (_autoScroll) setState(() => _autoScroll = false);
    }
    return false;
  }

  void _backToReading(ReadingPosition pos) {
    setState(() => _autoScroll = true);
    _maybeAutoScroll(pos, force: true);
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    return StreamBuilder<ReadingPosition>(
      stream: audioHandler.positionStream,
      initialData: audioHandler.position,
      builder: (context, snapshot) {
        final pos = document.clampPosition(
          snapshot.data ?? const ReadingPosition(0, 0),
        );
        if (pos != _lastHandledPosition) {
          final chapterChanged =
              _lastHandledPosition != null &&
              _lastHandledPosition!.chapterIndex != pos.chapterIndex;
          _lastHandledPosition = pos;
          if (!_initialScrollDone || chapterChanged) {
            _initialScrollDone = true;
            _maybeAutoScroll(pos, force: true);
          } else {
            _maybeAutoScroll(pos);
          }
        }
        final chapter = document.chapters[pos.chapterIndex];
        final progress = document.progressAt(pos);
        return Scaffold(
          appBar: AppBar(
            title: Text(document.title, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                icon: const Icon(Icons.settings),
                tooltip: 'Paramètres',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.graphic_eq),
                tooltip: 'Ambiance',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MixerScreen()),
                ),
              ),
            ],
          ),
          drawer: _ChapterDrawer(
            document: document,
            position: pos,
            onJump: (target) {
              setState(() => _autoScroll = true);
              audioHandler.jumpTo(target);
            },
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        chapter.title,
                        style: Theme.of(context).textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      'Chapitre ${pos.chapterIndex + 1}/'
                      '${document.chapters.length} · '
                      '${(progress * 100).round()} %',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    NotificationListener<ScrollNotification>(
                      onNotification: _onScrollNotification,
                      child: ListView.builder(
                        key: _listKey,
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: chapter.sentences.length,
                        itemBuilder: (context, i) {
                          final sentence = chapter.sentences[i];
                          final current = i == pos.sentenceIndex;
                          return InkWell(
                            key: _keyFor(pos.chapterIndex, i),
                            onTap: () {
                              setState(() => _autoScroll = true);
                              audioHandler.jumpTo(
                                ReadingPosition(pos.chapterIndex, i),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: current
                                    ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                    : null,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                sentence.text,
                                style: const TextStyle(
                                  fontSize: 17,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    if (!_autoScroll)
                      Positioned(
                        right: 16,
                        bottom: 16,
                        child: FilledButton.tonalIcon(
                          onPressed: () => _backToReading(pos),
                          icon: const Icon(Icons.my_location, size: 18),
                          label: const Text('Revenir à la lecture'),
                        ),
                      ),
                  ],
                ),
              ),
              _Controls(),
            ],
          ),
        );
      },
    );
  }
}

/// Sommaire : chapitre courant mis en évidence, liste défilée
/// automatiquement jusqu'à lui à l'ouverture, progression du livre.
class _ChapterDrawer extends StatefulWidget {
  final ReadingDocument document;
  final ReadingPosition position;
  final void Function(ReadingPosition) onJump;

  const _ChapterDrawer({
    required this.document,
    required this.position,
    required this.onJump,
  });

  @override
  State<_ChapterDrawer> createState() => _ChapterDrawerState();
}

class _ChapterDrawerState extends State<_ChapterDrawer> {
  static const _tileHeight = 64.0;
  late final ScrollController _controller;
  final _currentKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _controller = ScrollController(
      initialScrollOffset:
          (widget.position.chapterIndex * _tileHeight - _tileHeight * 2).clamp(
            0.0,
            double.infinity,
          ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _currentKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: const Duration(milliseconds: 250),
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final pos = widget.position;
    final progress = document.progressAt(pos);
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: const Text('Table des matières'),
              subtitle: Text(
                'Chapitre ${pos.chapterIndex + 1} sur '
                '${document.chapters.length} · '
                '${(progress * 100).round()} % du livre',
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 3,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: _controller,
                itemCount: document.chapters.length,
                itemBuilder: (context, i) {
                  final current = i == pos.chapterIndex;
                  return ListTile(
                    key: current ? _currentKey : null,
                    selected: current,
                    selectedTileColor: Theme.of(context)
                        .colorScheme
                        .primaryContainer,
                    leading: current
                        ? const Icon(Icons.play_arrow, size: 20)
                        : const SizedBox(width: 20),
                    title: Text(
                      document.chapters[i].title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${document.chapters[i].sentences.length} phrases',
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      widget.onJump(ReadingPosition(i, 0));
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: StreamBuilder<PlaybackState>(
        stream: audioHandler.playbackState,
        builder: (context, snapshot) {
          final playing = snapshot.data?.playing ?? false;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 36,
                icon: const Icon(Icons.skip_previous),
                tooltip: 'Phrase précédente',
                onPressed: audioHandler.skipToPrevious,
              ),
              IconButton(
                iconSize: 56,
                icon: Icon(
                  playing
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_filled,
                ),
                tooltip: playing ? 'Pause (voix et ambiance)' : 'Lecture',
                onPressed: playing ? audioHandler.pause : audioHandler.play,
              ),
              IconButton(
                iconSize: 36,
                icon: const Icon(Icons.skip_next),
                tooltip: 'Phrase suivante',
                onPressed: audioHandler.skipToNext,
              ),
              const SleepTimerButton(),
            ],
          );
        },
      ),
    );
  }
}
