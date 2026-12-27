import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/epub_import.dart';
import '../services/library_store.dart';
import 'mixer_screen.dart';
import 'reader_screen.dart';
import 'settings_screen.dart';

/// Bibliothèque persistée : les livres importés et leur position de
/// lecture survivent aux fermetures et aux mises à jour de l'app.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final LibraryStore _store = LibraryStore();
  List<LibraryEntry> _library = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    // Bibliothèque illisible = accueil vide, jamais un chargement éternel.
    var entries = <LibraryEntry>[];
    try {
      entries = await _store.load().timeout(const Duration(seconds: 5));
    } catch (_) {}
    if (mounted) {
      setState(() {
        _library = entries;
        _loading = false;
      });
    }
  }

  void _snack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _importEpub() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['epub'],
    );
    if (file == null) return;
    setState(() => _loading = true);
    try {
      final bytes = await file.readAsBytes();
      final doc = await importEpub(
        bytes,
        fallbackTitle: file.name.replaceAll('.epub', ''),
      );
      // Copie dans le dossier de l'app : le fichier d'origine peut
      // disparaître, le livre reste dans la bibliothèque.
      await _store.addEpub(bytes, doc);
      await _reload();
    } catch (e) {
      _snack('EPUB illisible : $e');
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
      await _store.addText(
        titleController.text.trim().isEmpty
            ? 'Texte collé'
            : titleController.text.trim(),
        textController.text,
      );
      await _reload();
    }
  }

  Future<void> _open(LibraryEntry entry) async {
    setState(() => _loading = true);
    try {
      final doc = await _store.open(entry);
      if (doc.chapters.isEmpty) {
        _snack('Livre vide ou illisible.');
        return;
      }
      // Reprise là où l'écoute s'était arrêtée.
      await audioHandler.loadDocument(
        doc,
        start: doc.clampPosition(entry.position),
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ReaderScreen(document: doc)),
      );
      await _reload(); // position à jour dans la liste
    } catch (e) {
      _snack('Ouverture impossible : $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(LibraryEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retirer de la bibliothèque ?'),
        content: Text(
          '« ${entry.title} » et sa position de lecture seront supprimés '
          'de l\'app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _store.remove(entry.id);
      await _reload();
    }
  }

  String _subtitle(LibraryEntry entry) {
    final parts = <String>[
      if (entry.author != null && entry.author!.isNotEmpty) entry.author!,
      '${entry.chapterCount} chapitres',
      '${entry.sentenceCount} phrases',
    ];
    if (entry.hasStarted) {
      parts.add('reprendre au chapitre ${entry.position.chapterIndex + 1}');
    }
    return parts.join(' · ');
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
                final entry = _library[i];
                return ListTile(
                  leading: Icon(
                    entry.kind == 'epub'
                        ? Icons.menu_book
                        : Icons.article_outlined,
                  ),
                  title: Text(entry.title),
                  subtitle: Text(_subtitle(entry)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Retirer de la bibliothèque',
                    onPressed: () => _delete(entry),
                  ),
                  onTap: () => _open(entry),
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
