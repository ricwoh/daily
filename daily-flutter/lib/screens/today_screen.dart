import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_store.dart';
import '../theme/app_theme.dart';
import '../widgets/quick_capture_sheet.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final todayWeather = store.weather.isNotEmpty ? store.weather.first : null;
    final todosToday = store.tasks.where((t) => !t.done).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Heute')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showQuickCaptureSheet(context),
        child: const Icon(Icons.mic),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (todayWeather != null) _WeatherCard(weather: todayWeather),
          const SizedBox(height: 20),
          const Text('Tagesplan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (store.planToday.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Noch kein Plan für heute.', style: TextStyle(color: AppColors.text2)),
            ),
          for (final ev in store.planToday) _PlanTile(event: ev),
          const SizedBox(height: 24),
          const Text('To-Dos heute', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (todosToday.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Alles erledigt 🎉', style: TextStyle(color: AppColors.text2)),
            ),
          for (final t in todosToday)
            CheckboxListTile(
              value: t.done,
              onChanged: (_) => context.read<AppStore>().toggleTask(t),
              title: Text(t.title),
              subtitle: t.meta.isNotEmpty ? Text(t.meta, style: const TextStyle(color: AppColors.text2)) : null,
              activeColor: AppColors.accent,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.weather});
  final dynamic weather;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(weather.rainy ? Icons.umbrella : Icons.wb_sunny, size: 40, color: AppColors.accent),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${weather.temp}°C · ${weather.desc}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(weather.outfit, style: const TextStyle(color: AppColors.text2)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.event});
  final dynamic event;

  @override
  Widget build(BuildContext context) {
    final EventCategory cat = event.cat;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: event.now ? AppColors.accentSoft : AppColors.bgElev,
        borderRadius: BorderRadius.circular(12),
        border: event.now ? Border.all(color: AppColors.accent) : null,
      ),
      child: Row(
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: cat.color, shape: BoxShape.circle)),
          const SizedBox(width: 12),
          SizedBox(width: 48, child: Text(event.time, style: const TextStyle(fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: const TextStyle(fontWeight: FontWeight.w500)),
                Text(event.meta, style: const TextStyle(color: AppColors.text2, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
