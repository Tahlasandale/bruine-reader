import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models/document.dart';
import 'mixer_screen.dart';
import 'sleep_timer_sheet.dart';
import 'settings_screen.dart';

class ReaderScreen extends StatelessWidget {
  final ReadingDocument document;
  const ReaderScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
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
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              const ListTile(title: Text('Table des matières')),
              for (var i = 0; i < document.chapters.length; i++)
                ListTile(
                  title: Text(document.chapters[i].title),
                  subtitle: Text(
                    '${document.chapters[i].sentences.length} phrases',
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    audioHandler.jumpTo(ReadingPosition(i, 0));
                  },
                ),
            ],
          ),
        ),
      ),
      body: StreamBuilder<ReadingPosition>(
        stream: audioHandler.positionStream,
        initialData: audioHandler.position,
        builder: (context, snapshot) {
          final pos = snapshot.data ?? const ReadingPosition(0, 0);
          final chapter = document.chapters[pos.chapterIndex];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    chapter.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: chapter.sentences.length,
                  itemBuilder: (context, i) {
                    final sentence = chapter.sentences[i];
                    final current = i == pos.sentenceIndex;
                    return InkWell(
                      onTap: () => audioHandler.jumpTo(
                        ReadingPosition(pos.chapterIndex, i),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: current
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          sentence.text,
                          style: const TextStyle(fontSize: 17, height: 1.45),
                        ),
                      ),
                    );
                  },
                ),
              ),
              _Controls(),
            ],
          );
        },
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
