import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/task_model.dart';
import '../models/notification_record.dart';
import '../services/notification_service.dart';

class TaskProvider with ChangeNotifier {
  List<AcademicTask> _tasks = [];
  StreamSubscription<QuerySnapshot>? _taskSubscription;

  // ── Cognitive factors ─────────────────────────────────────────────────────
  double _stress     = 0.5;
  double _sleep      = 0.5;
  double _fatigue    = 0.5;
  double _motivation = 0.5;
  double _userEnergy = 0.5;

  // ── In-app notification log ───────────────────────────────────────────────
  final List<NotificationRecord> _inAppNotifications = [];
  // IDs of computed upcoming reminders the user has dismissed
  final Set<String> _dismissedReminderIds = {};

  // ── Manual override: tasks the user explicitly added to today despite being
  //    over cognitive capacity
  final Set<String> _forcedTodayTaskIds = {};

  // ── Streak tracking (computed from completedAt, no separate storage) ────────
  // _currentStreak / _longestStreak are kept only as a cache for notifyListeners
  // when tasks load; the real source of truth is _computeStreaks().

  // ── Getters ───────────────────────────────────────────────────────────────
  List<AcademicTask> get tasks          => _tasks;
  List<AcademicTask> get pendingTasks   => _tasks.where((t) => !t.isCompleted).toList();
  List<AcademicTask> get completedTasks => _tasks.where((t) =>  t.isCompleted).toList();

  /// Tasks whose AI-assigned date (scheduledDate) is today.
  /// For backward-compat, tasks without scheduledDate fall back to day-name match.
  List<AcademicTask> get todaysTasks => tasksForDate(DateTime.now());

  /// Returns pending tasks whose scheduled date matches [date].
  List<AcademicTask> tasksForDate(DateTime date) {
    final target = DateTime(date.year, date.month, date.day);
    return pendingTasks.where((t) => t.isScheduledForDate(target)).toList();
  }

  /// Returns ALL tasks (pending + completed) whose scheduled date matches [date].
  /// Used by TimetableScreen so completed tasks also appear in the day view.
  List<AcademicTask> allTasksForDate(DateTime date) {
    final target = DateTime(date.year, date.month, date.day);
    return _tasks.where((t) => t.isScheduledForDate(target)).toList();
  }

  /// What to show on the "AI Задачи за денес" screen.
  /// Only tasks strictly scheduled for today — no fallback to all pending.
  List<AcademicTask> get optimizedTasksForToday => todaysTasks;

  // ── Cognitive filter for today ────────────────────────────────────────────
  // Complexity point costs
  static const Map<TaskComplexity, int> _complexityCost = {
    TaskComplexity.high:   3,
    TaskComplexity.medium: 2,
    TaskComplexity.low:    1,
  };

  // ── Force-include API ─────────────────────────────────────────────────────

  /// Move an over-capacity task into today's active plan.
  void forceIncludeToday(String taskId) {
    _forcedTodayTaskIds.add(taskId);
    notifyListeners();
  }

  /// Remove a previously force-included task from today's active plan.
  void removeForceInclude(String taskId) {
    _forcedTodayTaskIds.remove(taskId);
    notifyListeners();
  }

  bool isForcedToday(String taskId) => _forcedTodayTaskIds.contains(taskId);

  /// Returns only those of today's pending tasks that fit within the user's
  /// current cognitive capacity, sorted by AI priority score.
  ///
  /// Budget rules (based on [_userEnergy]):
  ///   • Minute budget  = energy × 360  (max 6 h at 100 % energy)
  ///   • Point  budget  = energy × 12   (complexity points; High=3, Med=2, Low=1)
  ///   • URGENT tasks (urgency ≥ 0.85) are always included regardless of budget.
  ///   • Manually forced tasks are always included regardless of budget.
  ///
  /// Tasks that don't fit are exposed via [overCapacityTasksForToday].
  List<AcademicTask> get cognitivelyFilteredTasksForToday {
    final allToday = todaysTasks;
    if (allToday.isEmpty) return [];

    final minBudget = (_userEnergy * 360).round();
    final ptsBudget = (_userEnergy * 12).round();

    double score(AcademicTask t) {
      final match = 1.0 - (t.cognitiveWeight - _userEnergy).abs();
      return t.urgencyScore * 0.6 + match * 0.4;
    }

    final sorted = [...allToday]..sort((a, b) => score(b).compareTo(score(a)));

    final included = <AcademicTask>[];
    int usedMin = 0, usedPts = 0;

    for (final task in sorted) {
      final pts    = _complexityCost[task.complexity]!;
      final urgent = task.urgencyScore >= 0.85;
      final forced = _forcedTodayTaskIds.contains(task.id);

      if (urgent || forced ||
          (usedMin + task.durationMinutes <= minBudget &&
           usedPts + pts <= ptsBudget)) {
        included.add(task);
        if (!urgent && !forced) {
          usedMin += task.durationMinutes;
          usedPts += pts;
        }
      }
    }

    // Sort by time slot
    included.sort((a, b) {
      final ta = _slotStartMinutes(a.suggestedTimeSlot);
      final tb = _slotStartMinutes(b.suggestedTimeSlot);
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return ta.compareTo(tb);
    });
    return included;
  }

  /// Today's pending tasks that were excluded because they exceed cognitive capacity.
  /// Does NOT include force-included tasks.
  List<AcademicTask> get overCapacityTasksForToday {
    final all      = todaysTasks.toSet();
    final filtered = cognitivelyFilteredTasksForToday.toSet();
    return all
        .difference(filtered)
        .where((t) => !_forcedTodayTaskIds.contains(t.id))
        .toList()
      ..sort((a, b) => b.urgencyScore.compareTo(a.urgencyScore));
  }

  static int? _slotStartMinutes(String? slot) {
    if (slot == null || slot.isEmpty) return null;
    try {
      final p = slot.split(RegExp(r'[–\-]'));
      final t = p[0].trim().split(':');
      return int.parse(t[0]) * 60 + int.parse(t[1]);
    } catch (_) { return null; }
  }

  double get userEnergy    => _userEnergy;
  double get stress        => _stress;
  double get sleep         => _sleep;
  double get fatigue       => _fatigue;
  double get motivation    => _motivation;

  /// Total number of unique calendar days on which at least one task was completed.
  int get currentStreak {
    final days = completedTasks
        .where((t) => t.completedAt != null)
        .map((t) => DateTime(
      t.completedAt!.year,
      t.completedAt!.month,
      t.completedAt!.day,
    ))
        .toSet();
    return days.length;
  }

  /// Longest run of consecutive days that each had at least one completion.
  int get longestStreak {
    final days = completedTasks
        .where((t) => t.completedAt != null)
        .map((t) => DateTime(
      t.completedAt!.year,
      t.completedAt!.month,
      t.completedAt!.day,
    ))
        .toSet()
        .toList()
      ..sort();
    if (days.isEmpty) return 0;
    int best = 1, run = 1;
    for (int i = 1; i < days.length; i++) {
      if (days[i].difference(days[i - 1]).inDays == 1) {
        run++;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
    return best;
  }

  // ── In-app notification API ───────────────────────────────────────────────

  List<NotificationRecord> get inAppNotifications =>
      List.unmodifiable(_inAppNotifications);

  int get unreadNotificationCount =>
      _inAppNotifications.where((n) => !n.isRead).length;

  void addInAppNotification(NotificationRecord record) {
    _inAppNotifications.insert(0, record); // newest first
    notifyListeners();
  }

  void markAllNotificationsRead() {
    for (final n in _inAppNotifications) {
      n.isRead = true;
    }
    notifyListeners();
  }

  /// Delete a single notification by id.
  /// Works for both manually added records and computed upcoming reminders.
  void removeNotification(String id) {
    final exists = _inAppNotifications.any((n) => n.id == id);
    if (exists) {
      _inAppNotifications.removeWhere((n) => n.id == id);
    } else {
      // It's a computed upcoming reminder — suppress it
      _dismissedReminderIds.add(id);
    }
    notifyListeners();
  }

  void clearInAppNotifications() {
    _inAppNotifications.clear();
    notifyListeners();
  }

  /// Upcoming scheduled reminders computed live from pending tasks.
  /// Only returns reminders whose fire-time is still in the future.
  List<NotificationRecord> get upcomingReminders {
    final records = <NotificationRecord>[];
    final now = DateTime.now();

    for (final task in pendingTasks) {
      // Deadline-eve reminder (fires 1 day before deadline)
      final deadlineReminder = task.deadline.subtract(const Duration(days: 1));
      if (deadlineReminder.isAfter(now)) {
        records.add(NotificationRecord(
          id: 'deadline_${task.id}',
          title: '⏳ AI Потсетник: Рокот е утре!',
          body: "'${task.title}' треба да се заврши утре.",
          scheduledFor: deadlineReminder,
          type: NotificationRecordType.deadline,
          taskTitle: task.title,
        ));
      }

      final startTime = task.suggestedStartTime;
      if (startTime != null) {
        // At-task reminder
        if (startTime.isAfter(now)) {
          records.add(NotificationRecord(
            id: 'today_${task.id}',
            title: '📚 Време е за задача!',
            body: "'${task.title}' е закажана за ${task.suggestedTimeSlot}.",
            scheduledFor: startTime,
            type: NotificationRecordType.todayTask,
            taskTitle: task.title,
          ));
        }
        // 15-min pre-task reminder
        final preTime = startTime.subtract(const Duration(minutes: 15));
        if (preTime.isAfter(now)) {
          records.add(NotificationRecord(
            id: 'pre15_${task.id}',
            title: '⏰ За 15 мин: ${task.title}',
            body: 'Подготви се — задачата почнува за 15 минути!',
            scheduledFor: preTime,
            type: NotificationRecordType.preTask,
            taskTitle: task.title,
          ));
        }
      }
    }

    records.sort((a, b) => a.scheduledFor.compareTo(b.scheduledFor));
    return records
        .where((r) => !_dismissedReminderIds.contains(r.id))
        .toList();
  }

  // ── Firestore real-time listener ──────────────────────────────────────────

  /// Call this when the user logs in (from AuthWrapper).
  void listenToUserTasks(String userId) {
    _taskSubscription?.cancel();

    // Restore previously saved cognitive state before tasks load
    _loadCognitiveState(userId);

    _taskSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('tasks')
        .snapshots()
        .listen(
          (snapshot) {
        _tasks = snapshot.docs
            .map((doc) => AcademicTask.fromMap(doc.data()))
            .toList();
        _optimizeSchedule();
        notifyListeners();
        // Distribute tasks intelligently across coming days
        _smartDistributeTasks(userId);
      },
      onError: (e) => debugPrint('TaskProvider stream error: $e'),
    );
  }

  /// Smart distributor: spreads ALL pending tasks evenly across
  /// today + next 3 days (the visible 4-day window), max [_maxPerDay] per day,
  /// then assigns each day's tasks sequential non-overlapping time slots
  /// (with a 15-min break between tasks).
  static const int _maxPerDay  = 4;
  static const int _windowDays = 3; // today + 3 more days
  // Work day starts at 09:00; high-complexity tasks at 08:00
  static const int _dayStartHour = 9;
  static const int _breakMinutes = 15;

  bool _distributionRunning = false;

  Future<void> _smartDistributeTasks(String userId) async {
    if (_distributionRunning) return;
    _distributionRunning = true;

    try {
      final now   = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final windowEnd = today.add(const Duration(days: _windowDays));

      // ── 1. Collect tasks that need a new date ─────────────────────────────
      // Also includes today's tasks whose time slot has already passed — those
      // are carried over to the next available day automatically.
      final needsDate = pendingTasks.where((t) {
        if (t.scheduledDate == null) return true;
        final sd = DateTime(
            t.scheduledDate!.year, t.scheduledDate!.month, t.scheduledDate!.day);
        if (sd.isBefore(today)) return true;            // past date → reassign
        if (sd.isAfter(windowEnd)) return true;         // beyond window → pull in
        // Today's task: if its time slot has already passed → carry over
        if (sd == today && t.suggestedTimeSlot != null) {
          final start = t.suggestedStartTime;
          if (start != null && start.isBefore(now)) return true;
        }
        return false;
      }).toList();

      // Track which tasks are "today carry-overs" so we start search from tomorrow
      final todayCarryOvers = needsDate
          .where((t) {
            if (t.scheduledDate == null) return false;
            final sd = DateTime(t.scheduledDate!.year,
                t.scheduledDate!.month, t.scheduledDate!.day);
            if (sd != today) return false;
            final start = t.suggestedStartTime;
            return start != null && start.isBefore(now);
          })
          .map((t) => t.id)
          .toSet();

      // Sort all pending tasks by deadline ascending (most urgent first)
      final allPending = List<AcademicTask>.from(pendingTasks)
        ..sort((a, b) => a.deadline.compareTo(b.deadline));

      // ── 2. Build load map from tasks already in the window ────────────────
      final Map<DateTime, int> load = {};
      for (final t in pendingTasks) {
        if (t.scheduledDate == null) continue;
        final sd = DateTime(
            t.scheduledDate!.year, t.scheduledDate!.month, t.scheduledDate!.day);
        if (!sd.isBefore(today) && !sd.isAfter(windowEnd)) {
          load[sd] = (load[sd] ?? 0) + 1;
        }
      }

      // ── 3. Assign each homeless task to a day ─────────────────────────────
      for (final task in needsDate) {
        final deadlineDay = DateTime(
            task.deadline.year, task.deadline.month, task.deadline.day);
        final isCarryOver = todayCarryOvers.contains(task.id);

        // Carry-overs must NOT go back to today (their slot already passed).
        // Tasks with a past deadline that are carry-overs go to tomorrow.
        if (deadlineDay.isBefore(today) && !isCarryOver) {
          _bumpLoad(task, today, load);
          continue;
        }

        // Carry-overs start search from tomorrow; others from today.
        final startOff  = isCarryOver ? 1 : 0;
        final latestDay = deadlineDay.isBefore(windowEnd) ? deadlineDay : windowEnd;
        final maxOff    = latestDay.difference(today).inDays;

        DateTime? pick;
        for (int off = startOff; off <= maxOff; off++) {
          final c = today.add(Duration(days: off));
          if ((load[c] ?? 0) < _maxPerDay) { pick = c; break; }
        }
        // Spill beyond window if still no room
        if (pick == null) {
          for (int off = _windowDays + 1; off <= _windowDays + 10; off++) {
            final c = today.add(Duration(days: off));
            if ((load[c] ?? 0) < _maxPerDay) { pick = c; break; }
          }
        }
        // Absolute last resort: tomorrow (never put expired task back on today)
        pick ??= isCarryOver
            ? today.add(const Duration(days: 1))
            : today;
        _bumpLoad(task, pick, load);
      }

      // ── 4. Assign / validate time slots, day by day ──────────────────────
      // Strategy: honour the task's existing AI-suggested slot when possible.
      // Sort tasks by their preferred start time so earlier-preferred tasks
      // claim their slot first; if the preferred start is already occupied
      // (cursor is past it), pack immediately after the cursor.
      final Map<DateTime, List<AcademicTask>> byDay = {};
      for (final t in allPending) {
        if (t.scheduledDate == null) continue;
        final sd = DateTime(
            t.scheduledDate!.year, t.scheduledDate!.month, t.scheduledDate!.day);
        byDay.putIfAbsent(sd, () => []).add(t);
      }

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      for (final entry in byDay.entries) {
        final dayDate  = entry.key;
        final dayTasks = entry.value;

        // Sort by preferred start time (existing suggestedTimeSlot).
        // Tasks without a slot go last, sorted by complexity then deadline.
        dayTasks.sort((a, b) {
          final ta = _slotStartMinutes(a.suggestedTimeSlot);
          final tb = _slotStartMinutes(b.suggestedTimeSlot);
          if (ta != null && tb != null) return ta.compareTo(tb);
          if (ta != null) return -1; // a has preference → earlier
          if (tb != null) return  1; // b has preference → earlier
          final cmpC = b.complexity.index.compareTo(a.complexity.index);
          return cmpC != 0 ? cmpC : a.deadline.compareTo(b.deadline);
        });

        // Cursor: earliest minute we can start the next task
        int cursor = dayDate == today
            ? (now.hour * 60 + now.minute + 15)
            : (_dayStartHour * 60);
        cursor = ((cursor / 15).ceil()) * 15; // snap to 15-min boundary
        if (cursor < 8 * 60) cursor = 8 * 60; // never before 08:00

        for (final task in dayTasks) {
          // Try to honour the task's preferred start
          final preferred = _slotStartMinutes(task.suggestedTimeSlot);
          final startMin  = (preferred != null && preferred >= cursor)
              ? preferred   // fits → use it
              : cursor;     // doesn't fit → pack right after previous

          // Snap to 15-min boundary for display cleanliness
          final snapped = ((startMin / 15).round()) * 15;
          final endMin  = snapped + task.durationMinutes;
          final slot    = '${_fmt(snapped)} – ${_fmt(endMin)}';

          final changed = task.suggestedTimeSlot != slot ||
                          task.scheduledDate     != dayDate;

          task.suggestedTimeSlot = slot;
          task.scheduledDate     = dayDate;

          if (changed) {
            try {
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .collection('tasks')
                  .doc(task.id)
                  .update({
                'scheduledDate':     Timestamp.fromDate(dayDate),
                'suggestedTimeSlot': slot,
              });
            } catch (e) {
              debugPrint('Slot update error for ${task.id}: $e');
            }
          }

          cursor = endMin + _breakMinutes; // next task starts after break
        } // end for (task in dayTasks)
      } // end for (entry in byDay.entries)

      notifyListeners();
    } finally {
      _distributionRunning = false;
    }
  }

  /// Increments load count and marks the task's scheduledDate in memory.
  void _bumpLoad(AcademicTask task, DateTime date, Map<DateTime, int> load) {
    load[date] = (load[date] ?? 0) + 1;
    task.scheduledDate = date;
  }

  /// Format total minutes → "HH:MM"
  static String _fmt(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  // ── Cognitive state persistence ───────────────────────────────────────────

  Future<void> _loadCognitiveState(String userId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();
      if (!doc.exists || doc.data() == null) return;
      final data = doc.data()!;
      final s  = (data['stress']     as num?)?.toDouble();
      final sl = (data['sleep']      as num?)?.toDouble();
      final f  = (data['fatigue']    as num?)?.toDouble();
      final m  = (data['motivation'] as num?)?.toDouble();
      if (s == null || sl == null || f == null || m == null) return;
      _stress     = s;
      _sleep      = sl;
      _fatigue    = f;
      _motivation = m;
      final capacity =
          (_sleep * 0.4 + _motivation * 0.3) - (_stress * 0.15 + _fatigue * 0.15);
      _userEnergy = capacity.clamp(0.1, 1.0);

      notifyListeners();
    } catch (e) {
      debugPrint('TaskProvider: failed to load cognitive state: $e');
    }
  }

  Future<void> _saveCognitiveState(String userId) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .set({
        'stress':     _stress,
        'sleep':      _sleep,
        'fatigue':    _fatigue,
        'motivation': _motivation,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('TaskProvider: failed to save cognitive state: $e');
    }
  }

  /// Call this when the user logs out.
  void stopListening() {
    _taskSubscription?.cancel();
    _taskSubscription = null;
    _tasks = [];
    notifyListeners();
  }

  // ── Cognitive factors ─────────────────────────────────────────────────────

  void setCognitiveFactors({
    required double stress,
    required double sleep,
    required double fatigue,
    required double motivation,
  }) {
    _stress     = stress;
    _sleep      = sleep;
    _fatigue    = fatigue;
    _motivation = motivation;

    final capacity =
        (sleep * 0.4 + motivation * 0.3) - (stress * 0.15 + fatigue * 0.15);
    _userEnergy = capacity.clamp(0.1, 1.0);

    _optimizeSchedule();
    NotificationService.scheduleDailyMorningReport(_userEnergy);

    // Persist so the values survive app restart
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) _saveCognitiveState(user.uid);

    notifyListeners();
  }

  /// Legacy setter kept for backward compatibility.
  void setEnergy(double value) {
    _userEnergy = value;
    _optimizeSchedule();
    NotificationService.scheduleDailyMorningReport(_userEnergy);
    notifyListeners();
  }

  // ── CRUD ──────────────────────────────────────────────────────────────────

  Future<void> addTask(AcademicTask task) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('tasks')
          .doc(task.id)
          .set(task.toMap());
    } else {
      // Offline fallback — keep in memory only
      _tasks.add(task);
      _optimizeSchedule();
      notifyListeners();
    }

    // Schedule deadline-eve reminder
    NotificationService.scheduleTaskReminder(task);

    // Schedule reminders at / before the task's suggested time if it's today
    if (task.isScheduledForToday) {
      NotificationService.scheduleTodayTaskReminder(task);
      NotificationService.schedulePreTaskReminder(task); // 15-min motivational
    }
  }

  /// Marks a task done/undone. Returns the new streak count when a new day
  /// is earned (used by the UI to show a celebration SnackBar), or 0 otherwise.
  Future<int> toggleTaskCompletion(String taskId) async {
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return 0;

    final newStatus   = !_tasks[index].isCompleted;
    final completedAt = newStatus ? DateTime.now() : null;

    // Snapshot the streak before the change so we can detect a new day.
    final streakBefore = currentStreak;

    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('tasks')
          .doc(taskId)
          .update({
        'isCompleted': newStatus,
        'completedAt': completedAt != null
            ? Timestamp.fromDate(completedAt)
            : null,
      });
      // Firestore listener will call notifyListeners() when the write lands.
    } else {
      _tasks[index].isCompleted = newStatus;
      _tasks[index].completedAt = completedAt;
      _optimizeSchedule();
      notifyListeners();
    }

    // Return new streak if it grew (for the SnackBar in the UI).
    final streakAfter = currentStreak;
    return (newStatus && streakAfter > streakBefore) ? streakAfter : 0;
  }

  Future<void> updateDeadline(String taskId, DateTime newDeadline) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('tasks')
          .doc(taskId)
          .update({'deadline': Timestamp.fromDate(newDeadline)});
    } else {
      final index = _tasks.indexWhere((t) => t.id == taskId);
      if (index != -1) {
        _tasks[index] = AcademicTask(
          id:              _tasks[index].id,
          title:           _tasks[index].title,
          complexity:      _tasks[index].complexity,
          deadline:        newDeadline,
          durationMinutes: _tasks[index].durationMinutes,
          isCompleted:     _tasks[index].isCompleted,
          completedAt:     _tasks[index].completedAt,
          suggestedDay:    _tasks[index].suggestedDay,
          suggestedTimeSlot: _tasks[index].suggestedTimeSlot,
          schedulingAdvice:  _tasks[index].schedulingAdvice,
          aiAdvice:          _tasks[index].aiAdvice,
          actualMinutes:     _tasks[index].actualMinutes,
        );
        _optimizeSchedule();
        notifyListeners();
      }
    }
  }

  Future<void> updateActualMinutes(String taskId, int minutes) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('tasks')
          .doc(taskId)
          .update({'actualMinutes': minutes});
    } else {
      final index = _tasks.indexWhere((t) => t.id == taskId);
      if (index != -1) {
        _tasks[index].actualMinutes = minutes;
        notifyListeners();
      }
    }
  }

  Future<void> deleteTask(String taskId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('tasks')
          .doc(taskId)
          .delete();
    } else {
      _tasks.removeWhere((t) => t.id == taskId);
      notifyListeners();
    }
  }

  // ── AI scheduling algorithm ───────────────────────────────────────────────

  void _optimizeSchedule() {
    _tasks.sort((a, b) {
      // Completed tasks always go to the bottom
      if (a.isCompleted && !b.isCompleted) return  1;
      if (!a.isCompleted && b.isCompleted) return -1;

      return _calculateAIPriority(b).compareTo(_calculateAIPriority(a));
    });
  }

  double _calculateAIPriority(AcademicTask task) {
    // 60 % urgency (deadline proximity) + 40 % cognitive match
    final urgencyPart    = task.urgencyScore * 0.6;
    final cognitiveMatch = 1.0 - (task.cognitiveWeight - _userEnergy).abs();
    final cognitivePart  = cognitiveMatch * 0.4;
    return urgencyPart + cognitivePart;
  }

  @override
  void dispose() {
    _taskSubscription?.cancel();
    super.dispose();
  }
}