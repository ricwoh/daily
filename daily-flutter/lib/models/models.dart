import 'package:flutter/foundation.dart';
import '../theme/app_theme.dart';

/// Ein Block im durchstrukturierten Tagesplan (Today-Screen).
class PlanEvent {
  PlanEvent({
    String? id,
    required this.time,
    required this.end,
    required this.title,
    required this.meta,
    required this.cat,
    this.now = false,
  }) : id = id ?? UniqueKey().toString();

  final String id;
  String time;
  String end;
  String title;
  String meta;
  EventCategory cat;
  bool now;
}

class TaskItem {
  TaskItem({
    String? id,
    required this.title,
    this.meta = '',
    this.done = false,
    this.important = false,
  }) : id = id ?? UniqueKey().toString();

  final String id;
  String title;
  String meta;
  bool done;
  bool important;
}

class Note {
  Note({
    String? id,
    required this.title,
    required this.body,
    required this.date,
    this.archived = false,
  }) : id = id ?? UniqueKey().toString();

  final String id;
  String title;
  String body;
  String date;
  bool archived;
}

class WeatherDay {
  WeatherDay({
    required this.label,
    required this.temp,
    required this.desc,
    required this.outfit,
    this.rainy = false,
  });

  final String label;
  final int temp;
  final String desc;
  final String outfit;
  final bool rainy;
}

/// Einfacher Kalendereintrag (Skelett: keine Wochenraster-Grid, nur Liste).
class CalEvent {
  CalEvent({
    String? id,
    required this.title,
    required this.date,
    required this.startMinutes,
    required this.durationMinutes,
    required this.cat,
  }) : id = id ?? UniqueKey().toString();

  final String id;
  String title;
  DateTime date;
  int startMinutes;
  int durationMinutes;
  EventCategory cat;

  int get startHour => startMinutes ~/ 60;
  int get startMinute => startMinutes % 60;
  String get startLabel =>
      '${startHour.toString().padLeft(2, '0')}:${startMinute.toString().padLeft(2, '0')}';
  int get endMinutes => startMinutes + durationMinutes;
  String get endLabel =>
      '${(endMinutes ~/ 60).toString().padLeft(2, '0')}:${(endMinutes % 60).toString().padLeft(2, '0')}';
}
