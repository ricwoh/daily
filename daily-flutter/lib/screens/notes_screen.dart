import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_store.dart';
import '../theme/app_theme.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  bool _showArchived = false;

  void _openEditor(BuildContext context, {Note? note}) {
    final titleController = TextEditingController(text: note?.title ?? '');
    final bodyController = TextEditingController(text: note?.body ?? '');

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.bgElev,
        title: Text(note == null ? 'Neue Notiz' : 'Notiz bearbeiten'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Titel'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: bodyController,
              maxLines: 5,
              minLines: 3,
              decoration: const InputDecoration(hintText: 'Text'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              final store = context.read<AppStore>();
              if (note == null) {
                store.addNote(titleController.text, bodyController.text);
              } else {
                store.updateNote(note, title: titleController.text, body: bodyController.text);
              }
              Navigator.pop(dialogContext);
            },
            child: const Text('Sichern'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final notes = store.notes.where((n) => n.archived == _showArchived).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notizen'),
        actions: [
          IconButton(
            icon: Icon(_showArchived ? Icons.notes : Icons.archive_outlined),
            tooltip: _showArchived ? 'Aktuelle anzeigen' : 'Archiv anzeigen',
            onPressed: () => setState(() => _showArchived = !_showArchived),
          ),
        ],
      ),
      floatingActionButton: _showArchived
          ? null
          : FloatingActionButton(
              onPressed: () => _openEditor(context),
              child: const Icon(Icons.add),
            ),
      body: notes.isEmpty
          ? Center(
              child: Text(
                _showArchived ? 'Keine archivierten Notizen.' : 'Keine Notizen.',
                style: const TextStyle(color: AppColors.text2),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: notes.length,
              itemBuilder: (context, index) {
                final n = notes[index];
                return Card(
                  child: ListTile(
                    onTap: () => _openEditor(context, note: n),
                    title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (n.body.isNotEmpty)
                          Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                        Text(n.date, style: const TextStyle(color: AppColors.text3, fontSize: 12)),
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        final store = context.read<AppStore>();
                        if (value == 'archive') store.toggleArchive(n);
                        if (value == 'delete') store.deleteNote(n);
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'archive', child: Text(n.archived ? 'Wiederherstellen' : 'Archivieren')),
                        const PopupMenuItem(value: 'delete', child: Text('Löschen')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
