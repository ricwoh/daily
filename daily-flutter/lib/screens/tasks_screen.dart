import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_store.dart';
import '../theme/app_theme.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    context.read<AppStore>().addTask(_controller.text);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();

    return Scaffold(
      appBar: AppBar(title: const Text('Aufgaben')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: 'Neue Aufgabe…',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(onPressed: _add, icon: const Icon(Icons.add)),
              ],
            ),
          ),
          Expanded(
            child: store.tasks.isEmpty
                ? const Center(child: Text('Keine Aufgaben.', style: TextStyle(color: AppColors.text2)))
                : ListView.builder(
                    itemCount: store.tasks.length,
                    itemBuilder: (context, index) {
                      final t = store.tasks[index];
                      return Dismissible(
                        key: ValueKey(t.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          color: AppColors.redA,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        onDismissed: (_) => context.read<AppStore>().deleteTask(t),
                        child: CheckboxListTile(
                          value: t.done,
                          onChanged: (_) => context.read<AppStore>().toggleTask(t),
                          title: Text(
                            t.title,
                            style: t.done ? const TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.text2) : null,
                          ),
                          subtitle: t.meta.isNotEmpty ? Text(t.meta, style: const TextStyle(color: AppColors.text2)) : null,
                          secondary: t.important ? const Icon(Icons.priority_high, color: AppColors.accent) : null,
                          activeColor: AppColors.accent,
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
