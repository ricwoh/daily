import 'package:flutter/foundation.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// Zentraler In-Memory-Store (keine Persistenz — Skelett-Stand,
/// analog zum aktuellen Swift-Prototyp).
class AppStore extends ChangeNotifier {
  AppStore() {
    _seedDemoData();
  }

  final List<PlanEvent> planToday = [];
  final List<TaskItem> tasks = [];
  final List<Note> notes = [];
  final List<WeatherDay> weather = [];
  final List<CalEvent> calendarEvents = [];

  void _seedDemoData() {
    planToday.addAll([
      PlanEvent(time: '09:00', end: '11:00', title: 'Fokuszeit · Daily-App', meta: 'jetzt · bis 11:00', cat: EventCategory.focus, now: true),
      PlanEvent(time: '11:00', end: '11:45', title: 'Sport · Kraft', meta: '45 min · Gym', cat: EventCategory.sport),
      PlanEvent(time: '12:00', end: '12:30', title: 'Mittagessen', meta: '30 min', cat: EventCategory.meal),
      PlanEvent(time: '12:30', end: '13:00', title: 'Chillen · Buch', meta: '30 min · geplant', cat: EventCategory.chill),
      PlanEvent(time: '13:00', end: '13:45', title: 'T-Shirts kaufen', meta: 'Voice-To-Do', cat: EventCategory.todo),
      PlanEvent(time: '14:00', end: '16:00', title: 'Schul-Block: Mathe + DE', meta: '2 h · Routine', cat: EventCategory.school),
    ]);

    tasks.addAll([
      TaskItem(title: 'Geschenk Oma überlegen', meta: 'Birthday Mai', important: true),
      TaskItem(title: 'Steuererklärung anfangen', meta: 'Sa · 3 h geplant', important: true),
      TaskItem(title: 'T-Shirts kaufen', meta: 'gestern 18:24'),
      TaskItem(title: 'Brille reinigen', meta: 'flexibel'),
      TaskItem(title: 'Pflanzen gießen', meta: '2× pro Woche'),
    ]);

    notes.addAll([
      Note(title: 'Ideen Daily-App', body: 'Grundgerüst zuerst, Design später in Figma.', date: 'heute · 09:12'),
      Note(title: 'Buch-Notizen: Deep Work', body: 'Konzentrierte Blöcke, keine Ablenkung, feste Zeiten.', date: 'gestern'),
      Note(title: 'Routine-Profil', body: 'Schule Mo-Fr 8-12, Sport Di+Do 17h, Schlaf 23h.', date: 'Mo'),
    ]);

    weather.addAll([
      WeatherDay(label: 'Heute', temp: 14, desc: 'Wolkig · leichter Wind', outfit: 'Jacke + Pullover, keine Mütze nötig'),
      WeatherDay(label: 'Morgen', temp: 11, desc: 'Regen am Nachmittag', outfit: 'Regenjacke + feste Schuhe', rainy: true),
    ]);

    final today = DateTime.now();
    calendarEvents.addAll([
      CalEvent(title: 'Schule', date: today, startMinutes: 8 * 60, durationMinutes: 4 * 60, cat: EventCategory.school),
      CalEvent(title: 'Lernen', date: today, startMinutes: 13 * 60, durationMinutes: 2 * 60, cat: EventCategory.focus),
      CalEvent(title: 'Sport', date: today, startMinutes: 17 * 60, durationMinutes: 60, cat: EventCategory.sport),
    ]);
  }

  // --- Aufgaben ---

  void addTask(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    tasks.insert(0, TaskItem(title: trimmed, meta: 'heute'));
    notifyListeners();
  }

  void toggleTask(TaskItem t) {
    t.done = !t.done;
    notifyListeners();
  }

  void deleteTask(TaskItem t) {
    tasks.removeWhere((e) => e.id == t.id);
    notifyListeners();
  }

  // --- Notizen ---

  void addNote(String title, String body) {
    final t = title.trim().isEmpty ? 'Neue Notiz' : title.trim();
    notes.insert(0, Note(title: t, body: body, date: 'heute · jetzt'));
    notifyListeners();
  }

  void updateNote(Note updated, {required String title, required String body}) {
    updated.title = title.trim().isEmpty ? 'Neue Notiz' : title.trim();
    updated.body = body;
    notifyListeners();
  }

  void toggleArchive(Note n) {
    n.archived = !n.archived;
    notifyListeners();
  }

  void deleteNote(Note n) {
    notes.removeWhere((e) => e.id == n.id);
    notifyListeners();
  }

  // --- Kalender ---

  void addCalendarEvent(CalEvent event) {
    calendarEvents.add(event);
    notifyListeners();
  }

  void deleteCalendarEvent(CalEvent e) {
    calendarEvents.removeWhere((x) => x.id == e.id);
    notifyListeners();
  }

  List<CalEvent> eventsOn(DateTime day) {
    final list = calendarEvents.where((e) =>
        e.date.year == day.year && e.date.month == day.month && e.date.day == day.day).toList();
    list.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return list;
  }

  // --- Schnellerfassung ---

  void quickAdd(String text, CaptureType type) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    switch (type) {
      case CaptureType.todo:
        addTask(trimmed);
      case CaptureType.note:
        addNote(trimmed, '');
      case CaptureType.event:
        final now = DateTime.now();
        addCalendarEvent(CalEvent(
          title: trimmed,
          date: DateTime(now.year, now.month, now.day),
          startMinutes: now.hour * 60 + now.minute,
          durationMinutes: 60,
          cat: EventCategory.focus,
        ));
    }
  }
}

enum CaptureType { todo, note, event }

extension CaptureTypeX on CaptureType {
  String get label {
    switch (this) {
      case CaptureType.todo:
        return 'To-Do';
      case CaptureType.note:
        return 'Notiz';
      case CaptureType.event:
        return 'Termin';
    }
  }
}
