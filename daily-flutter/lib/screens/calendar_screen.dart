import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/app_store.dart';
import '../theme/app_theme.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _selectedDay = DateTime.now();

  void _openNewEventDialog(BuildContext context) {
    final titleController = TextEditingController();
    TimeOfDay time = TimeOfDay.now();
    int durationMinutes = 60;
    EventCategory category = EventCategory.focus;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppColors.bgElev,
          title: const Text('Neuer Termin'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Titel'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(context: dialogContext, initialTime: time);
                        if (picked != null) setDialogState(() => time = picked);
                      },
                      child: Text('Start: ${time.format(dialogContext)}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: durationMinutes,
                decoration: const InputDecoration(labelText: 'Dauer'),
                items: const [30, 60, 90, 120, 180]
                    .map((m) => DropdownMenuItem(value: m, child: Text('$m min')))
                    .toList(),
                onChanged: (v) => setDialogState(() => durationMinutes = v ?? 60),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<EventCategory>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Kategorie'),
                items: EventCategory.values
                    .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                    .toList(),
                onChanged: (v) => setDialogState(() => category = v ?? EventCategory.focus),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Abbrechen')),
            FilledButton(
              onPressed: () {
                if (titleController.text.trim().isEmpty) return;
                context.read<AppStore>().addCalendarEvent(CalEvent(
                      title: titleController.text.trim(),
                      date: _selectedDay,
                      startMinutes: time.hour * 60 + time.minute,
                      durationMinutes: durationMinutes,
                      cat: category,
                    ));
                Navigator.pop(dialogContext);
              },
              child: const Text('Anlegen'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final events = store.eventsOn(_selectedDay);

    return Scaffold(
      appBar: AppBar(title: const Text('Kalender')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openNewEventDialog(context),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          _DayStrip(
            selectedDay: _selectedDay,
            onSelect: (day) => setState(() => _selectedDay = day),
          ),
          const Divider(height: 1),
          Expanded(
            child: events.isEmpty
                ? const Center(child: Text('Keine Termine an diesem Tag.', style: TextStyle(color: AppColors.text2)))
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: events.length,
                    itemBuilder: (context, index) {
                      final e = events[index];
                      return Dismissible(
                        key: ValueKey(e.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          color: AppColors.redA,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        onDismissed: (_) => context.read<AppStore>().deleteCalendarEvent(e),
                        child: Card(
                          child: ListTile(
                            leading: Container(width: 8, height: 8, decoration: BoxDecoration(color: e.cat.color, shape: BoxShape.circle)),
                            title: Text(e.title),
                            subtitle: Text('${e.startLabel} – ${e.endLabel} · ${e.cat.label}'),
                          ),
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

class _DayStrip extends StatelessWidget {
  const _DayStrip({required this.selectedDay, required this.onSelect});
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 3));
    final days = List.generate(14, (i) => start.add(Duration(days: i)));
    const weekdayLabels = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

    return SizedBox(
      height: 72,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: days.length,
        itemBuilder: (context, index) {
          final day = days[index];
          final isSelected = day.year == selectedDay.year && day.month == selectedDay.month && day.day == selectedDay.day;
          return GestureDetector(
            onTap: () => onSelect(day),
            child: Container(
              width: 48,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.accent : AppColors.bgElev,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(weekdayLabels[day.weekday - 1], style: TextStyle(fontSize: 11, color: isSelected ? Colors.black : AppColors.text2)),
                  Text('${day.day}', style: TextStyle(fontWeight: FontWeight.bold, color: isSelected ? Colors.black : Colors.white)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
