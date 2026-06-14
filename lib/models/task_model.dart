import 'package:cloud_firestore/cloud_firestore.dart';

enum TaskComplexity { low, medium, high }

class AcademicTask {
  final String id;
  final String title;
  final TaskComplexity complexity;
  final DateTime deadline;
  final int durationMinutes;
  bool isCompleted;
  DateTime? completedAt;

  // AI scheduling fields — populated after GPT-4 analysis
  final String? suggestedDay;        // e.g. "Денес", "Утре", "Во среда"
  String?       suggestedTimeSlot;   // e.g. "09:00 – 10:30"  (mutable: reassigned by distributor)
  final String? schedulingAdvice;    // e.g. "Рокот е за 2 дена — не одложувај"
  final String? aiAdvice;            // general AI tip for this task

  /// Concrete calendar date the AI assigned (computed from suggestedDay at save time).
  /// Stored in Firestore so it survives restarts and can be auto-rescheduled.
  DateTime? scheduledDate;

  // Actual time spent — edited by the user after completing the task
  int? actualMinutes;

  AcademicTask({
    required this.id,
    required this.title,
    required this.complexity,
    required this.deadline,
    required this.durationMinutes,
    this.isCompleted = false,
    this.completedAt,
    this.suggestedDay,
    this.suggestedTimeSlot,
    this.schedulingAdvice,
    this.aiAdvice,
    this.scheduledDate,
    this.actualMinutes,
  });

  // ── Resolve "Во Петок" / "Денес" / "Утре" → concrete DateTime ─────────────
  static DateTime resolveDayToDate(String suggestedDay) {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d     = suggestedDay.toLowerCase();

    if (d.isEmpty || d.contains('денес') || d.contains('today')) return today;
    if (d.contains('утре') || d.contains('tomorrow')) {
      return today.add(const Duration(days: 1));
    }

    const mkDays = [
      'понеделник', 'вторник', 'среда', 'четврток',
      'петок',      'сабота',  'недела',
    ];
    for (int i = 0; i < mkDays.length; i++) {
      if (d.contains(mkDays[i])) {
        final targetWeekday = i + 1; // 1 = Mon … 7 = Sun
        final daysUntil = (targetWeekday - now.weekday + 7) % 7;
        return today.add(Duration(days: daysUntil));
      }
    }

    return today; // fallback
  }

  // ── Cognitive weight ───────────────────────────────────────────────────────
  double get cognitiveWeight {
    switch (complexity) {
      case TaskComplexity.high:   return 0.9;
      case TaskComplexity.medium: return 0.5;
      case TaskComplexity.low:    return 0.2;
    }
  }

  // ── Urgency score (used for AI priority sorting) ───────────────────────────
  double get urgencyScore {
    final now    = DateTime.now();
    final today  = DateTime(now.year, now.month, now.day);
    final target = DateTime(deadline.year, deadline.month, deadline.day);
    final daysLeft = target.difference(today).inDays;
    if (daysLeft <= 0) return 1.0;
    if (daysLeft > 7)  return 0.1;
    return 1.0 - (daysLeft / 7);
  }

  // ── Whether the AI scheduled this task for today ───────────────────────────
  bool get isScheduledForToday {
    // Prefer the stored concrete date
    if (scheduledDate != null) {
      final now = DateTime.now();
      return scheduledDate!.year  == now.year  &&
             scheduledDate!.month == now.month &&
             scheduledDate!.day   == now.day;
    }
    // Legacy fallback: compare day name string
    if (suggestedDay == null || suggestedDay!.isEmpty) return false;
    final d = suggestedDay!.toLowerCase();
    if (d.contains('денес') || d.contains('today')) return true;
    const mkDays = [
      'понеделник', 'вторник', 'среда', 'четврток',
      'петок', 'сабота', 'недела',
    ];
    final todayName = mkDays[DateTime.now().weekday - 1];
    return d.contains(todayName);
  }

  // ── Whether this task is scheduled for a given date ───────────────────────
  bool isScheduledForDate(DateTime date) {
    final target = DateTime(date.year, date.month, date.day);

    // Primary: use the concrete stored date (always preferred)
    if (scheduledDate != null) {
      final sd = DateTime(
          scheduledDate!.year, scheduledDate!.month, scheduledDate!.day);
      return sd == target;
    }

    // Legacy fallback for tasks that haven't been migrated yet.
    // NOTE: tasks without scheduledDate should be picked up by _smartDistributeTasks
    // on the next load.  Until then, don't flood today with ALL unscheduled tasks —
    // only match if suggestedDay explicitly says "Денес"/"today" (not isDueToday,
    // which causes every overdue task to appear on today).
    if (suggestedDay == null || suggestedDay!.isEmpty) return false;
    final d = suggestedDay!.toLowerCase();

    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (target == today) {
      if (d.contains('денес') || d.contains('today')) return true;
      // Also match named weekday if it happens to be today
      const mkDays = ['понеделник', 'вторник', 'среда', 'четврток', 'петок', 'сабота', 'недела'];
      return d.contains(mkDays[now.weekday - 1]);
    }

    // For other days: match named weekday only
    const mkDays = ['понеделник', 'вторник', 'среда', 'четврток', 'петок', 'сабота', 'недела'];
    return d.contains(mkDays[date.weekday - 1]);
  }

  // ── Deadline falls on today ────────────────────────────────────────────────
  bool get isDueToday {
    final now = DateTime.now();
    return deadline.year  == now.year  &&
           deadline.month == now.month &&
           deadline.day   == now.day;
  }

  // ── Parse suggested start time using scheduledDate (or today as fallback) ──
  DateTime? get suggestedStartTime {
    if (suggestedTimeSlot == null || suggestedTimeSlot!.isEmpty) return null;
    try {
      final parts    = suggestedTimeSlot!.split(RegExp(r'[–\-]'));
      final startStr = parts[0].trim();
      final tp       = startStr.split(':');
      final hour     = int.parse(tp[0]);
      final minute   = int.parse(tp[1]);
      // Use scheduledDate when available so the reminder fires on the right day
      final base = scheduledDate ?? DateTime.now();
      return DateTime(base.year, base.month, base.day, hour, minute);
    } catch (_) {
      return null;
    }
  }

  // ── Firestore serialisation ────────────────────────────────────────────────
  Map<String, dynamic> toMap() {
    return {
      'id':              id,
      'title':           title,
      'complexity':      complexity.name,
      'deadline':        Timestamp.fromDate(deadline),
      'durationMinutes': durationMinutes,
      'isCompleted':     isCompleted,
      'completedAt':     completedAt != null
          ? Timestamp.fromDate(completedAt!)
          : null,
      'suggestedDay':      suggestedDay,
      'suggestedTimeSlot': suggestedTimeSlot,
      'schedulingAdvice':  schedulingAdvice,
      'aiAdvice':          aiAdvice,
      'scheduledDate':     scheduledDate != null
          ? Timestamp.fromDate(scheduledDate!)
          : null,
      'actualMinutes':     actualMinutes,
    };
  }

  factory AcademicTask.fromMap(Map<String, dynamic> map) {
    return AcademicTask(
      id:    map['id']    as String? ?? '',
      title: map['title'] as String? ?? '',
      complexity: TaskComplexity.values.firstWhere(
            (e) => e.name == (map['complexity'] as String? ?? 'medium'),
        orElse: () => TaskComplexity.medium,
      ),
      deadline: (map['deadline'] as Timestamp?)?.toDate() ??
          DateTime.now().add(const Duration(days: 1)),
      durationMinutes: (map['durationMinutes'] as num?)?.toInt() ?? 45,
      isCompleted:  map['isCompleted']  as bool? ?? false,
      completedAt: (map['completedAt']  as Timestamp?)?.toDate(),
      suggestedDay:      map['suggestedDay']      as String?,
      suggestedTimeSlot: map['suggestedTimeSlot'] as String?,
      schedulingAdvice:  map['schedulingAdvice']  as String?,
      aiAdvice:          map['aiAdvice']          as String?,
      scheduledDate:    (map['scheduledDate'] as Timestamp?)?.toDate(),
      actualMinutes:    (map['actualMinutes']  as num?)?.toInt(),
    );
  }
}
