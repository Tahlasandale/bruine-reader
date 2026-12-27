import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models/document.dart';
import '../services/epub_import.dart';
import 'mixer_screen.dart';
import 'reader_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<ReadingDocument> _library = [];
  bool _loading = false;

  Future<void> _importEpub() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['epub'],
    );
    if (file == null) return;
    setState(() => _loading = true);
    try {
      final doc = await importEpub(
        await file.readAsBytes(),
        fallbackTitle: file.name.replaceAll('.epub', ''),
      );
      setState(() => _library.add(doc));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('EPUB illisible : $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pasteText() async {
    final titleController = TextEditingController();
    final textController = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Coller un texte'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Titre'),
              ),
              TextField(
                controller: textController,
                decoration: const InputDecoration(labelText: 'Texte'),
                minLines: 5,
                maxLines: 12,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (ok == true && textController.text.trim().isNotEmpty) {
      setState(
        () => _library.add(
          documentFromText(
            titleController.text.trim().isEmpty
                ? 'Texte collé'
                : titleController.text.trim(),
            textController.text,
          ),
        ),
      );
    }
  }

  Future<void> _open(ReadingDocument doc) async {
    await audioHandler.loadDocument(doc);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReaderScreen(document: doc)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bruine'),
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _library.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Importez un EPUB ou collez un texte pour commencer '
                  'à écouter, avec la pluie en fond.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              itemCount: _library.length,
              itemBuilder: (context, i) {
                final doc = _library[i];
                return ListTile(
                  leading: const Icon(Icons.menu_book),
                  title: Text(doc.title),
                  subtitle: Text(
                    '${doc.author ?? ''} · ${doc.chapters.length} chapitres · ${doc.sentenceCount} phrases',
                  ),
                  onTap: () => _open(doc),
                );
              },
            ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'paste',
            onPressed: _pasteText,
            tooltip: 'Coller un texte',
            child: const Icon(Icons.content_paste),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'epub',
            onPressed: _importEpub,
            icon: const Icon(Icons.file_open),
            label: const Text('EPUB'),
          ),
        ],
      ),
    );
  }
}
