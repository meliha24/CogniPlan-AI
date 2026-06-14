import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/task_provider.dart';
import '../models/task_model.dart';

// ── Macedonian helpers ────────────────────────────────────────────────────────
const _mkWeekDaysShort = ['Пон', 'Вто', 'Сре', 'Чет', 'Пет', 'Саб', 'Нед'];
const _mkWeekDaysFull  = [
  'Понеделник', 'Вторник', 'Среда', 'Четврток',
  'Петок',      'Сабота',  'Недела',
]; // used in _mkDate
const _mkMonthsShort = [
  'Јан', 'Фев', 'Мар', 'Апр', 'Мај', 'Јун',
  'Јул', 'Авг', 'Сеп', 'Окт', 'Ное', 'Дек',
];
const _mkMonths = [
  'Јануари',   'Февруари', 'Март',     'Април',
  'Мај',       'Јуни',     'Јули',     'Август',
  'Септември', 'Октомври', 'Ноември',  'Декември',
];

String _mkDate(DateTime dt) =>
    '${_mkWeekDaysFull[dt.weekday - 1]}, ${dt.day} ${_mkMonths[dt.month - 1].toLowerCase()}';

// ── Time-slot parser ──────────────────────────────────────────────────────────
class _TimeRange {
  final int startHour, startMinute, endHour, endMinute;
  const _TimeRange(
      this.startHour, this.startMinute, this.endHour, this.endMinute);

  factory _TimeRange.parse(String slot) {
    try {
      final parts = slot.split(RegExp(r'[–\-]'));
      final s = parts[0].trim().split(':');
      final e = parts[1].trim().split(':');
      return _TimeRange(int.parse(s[0]), int.parse(s[1]),
          int.parse(e[0]), int.parse(e[1]));
    } catch (_) {
      return const _TimeRange(9, 0, 10, 0);
    }
  }
}

// ── Screen ────────────────────────────────────────────────────────────────────
class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  static const int _firstHour = 8;
  static const int _lastHour  = 22;

  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _selectedDate = _d(DateTime.now());
  }

  DateTime _d(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TaskProvider>(context);
    final now      = DateTime.now();
    final isToday  = _selectedDate == _d(now);

    final dayTasks   = provider.allTasksForDate(_selectedDate);
    final pendingDay = dayTasks.where((t) => !t.isCompleted).toList();
    final doneDay    = dayTasks.where((t) =>  t.isCompleted).toList();

    // Build hour → tasks map (all tasks, pending + completed)
    final Map<int, List<AcademicTask>> hourMap = {
      for (int h = _firstHour; h <= _lastHour; h++) h: <AcademicTask>[],
    };
    for (final task in dayTasks) {
      if (task.suggestedTimeSlot == null || task.suggestedTimeSlot!.isEmpty) continue;
      final tr = _TimeRange.parse(task.suggestedTimeSlot!);
      if (tr.startHour >= _firstHour && tr.startHour <= _lastHour) {
        hourMap[tr.startHour]!.add(task);
      }
    }

    final unscheduled = dayTasks
        .where((t) => t.suggestedTimeSlot == null || t.suggestedTimeSlot!.isEmpty)
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF6F4FB),
      appBar: AppBar(
        title: const Text('Дневен Распоред'),
        centerTitle: true,
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // Jump to today
          TextButton(
            onPressed: () => setState(() => _selectedDate = _d(DateTime.now())),
            child: const Text('Денес',
                style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Day tabs: today + next 3 days with tasks ────────────────────
          _buildDayTabs(provider),

          // ── Selected day label ──────────────────────────────────────────
          _buildSelectedDayLabel(isToday, now, pendingDay.length, doneDay.length),

          // ── Timeline ───────────────────────────────────────────────────
          Expanded(
            child: dayTasks.isEmpty
                ? _buildEmptyDay()
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: (_lastHour - _firstHour + 1) +
                        (unscheduled.isNotEmpty ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _lastHour - _firstHour + 1) {
                        return _buildUnscheduledSection(
                            context, unscheduled, provider);
                      }
                      final hour  = _firstHour + index;
                      final tasks = hourMap[hour]!;
                      final isNow = isToday && now.hour == hour;
                      final isPast = isToday
                          ? hour < now.hour
                          : _selectedDate.isBefore(_d(now));
                      return _buildHourRow(
                          context, hour, tasks, isNow, isPast, provider);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ── Day tabs: today + next 3 consecutive days (fixed 4-day window) ─────
  Widget _buildDayTabs(TaskProvider provider) {
    final today = _d(DateTime.now());
    // Always exactly: today, today+1, today+2, today+3
    final visibleDays = List.generate(4, (i) => today.add(Duration(days: i)));

    return Container(
      color: Colors.deepPurple.shade800,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
      child: Row(
        children: visibleDays
            .map((date) => _buildDayTab(date, today, provider))
            .toList(),
      ),
    );
  }

  Widget _buildDayTab(DateTime date, DateTime today, TaskProvider provider) {
    final isToday    = date == today;
    final isSelected = date == _selectedDate;
    final allTasks   = provider.allTasksForDate(date);
    final taskCount  = allTasks.length;
    final doneCount  = allTasks.where((t) => t.isCompleted).length;
    final allDone    = taskCount > 0 && doneCount == taskCount;

    final bgColor = isSelected
        ? Colors.white
        : isToday
            ? Colors.white.withValues(alpha: 0.18)
            : Colors.transparent;

    final textColor = isSelected ? Colors.deepPurple : Colors.white;
    final subColor  = isSelected
        ? Colors.deepPurple.withValues(alpha: 0.6)
        : Colors.white60;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedDate = date),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: isToday && !isSelected
                ? Border.all(color: Colors.white38, width: 1)
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Short day name
              Text(
                _mkWeekDaysShort[date.weekday - 1],
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: subColor,
                ),
              ),
              const SizedBox(height: 3),
              // Day number
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 4),
              // Month label
              Text(
                _mkMonthsShort[date.month - 1],
                style: TextStyle(fontSize: 9, color: subColor),
              ),
              const SizedBox(height: 6),
              // Task badge
              taskCount > 0
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (allDone ? Colors.green.shade600 : Colors.deepPurple)
                            : Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        allDone ? '✓ $taskCount' : '$taskCount',
                        style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white),
                      ),
                    )
                  : Container(
                      height: 18,
                      width: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                      child: const Center(
                        child: Text('—',
                            style: TextStyle(fontSize: 8, color: Colors.white30)),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Selected day label ────────────────────────────────────────────────────
  Widget _buildSelectedDayLabel(bool isToday, DateTime now, int pending, int done) {
    final total = pending + done;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 4,
              offset: const Offset(0, 2))
        ],
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _mkDate(_selectedDate),
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.deepPurple),
              ),
              if (isToday)
                Text(
                  DateFormat('HH:mm').format(now),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
            ],
          ),
          const Spacer(),
          if (total > 0) ...[
            // Done chip
            if (done > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, size: 12, color: Colors.green),
                    const SizedBox(width: 4),
                    Text('$done', style: const TextStyle(
                        fontSize: 12, color: Colors.green,
                        fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            if (done > 0 && pending > 0) const SizedBox(width: 6),
            // Pending chip
            if (pending > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$pending незавршен${pending == 1 ? 'а' : 'и'}',
                  style: const TextStyle(
                      fontSize: 12, color: Colors.deepPurple,
                      fontWeight: FontWeight.w600),
                ),
              ),
            if (pending == 0 && done > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text('Сè завршено ✅',
                    style: TextStyle(fontSize: 12, color: Colors.green,
                        fontWeight: FontWeight.w600)),
              ),
          ],
        ],
      ),
    );
  }

  // ── Empty day ─────────────────────────────────────────────────────────────
  Widget _buildEmptyDay() {
    final isPast = _selectedDate.isBefore(_d(DateTime.now()));
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isPast
                ? Icons.event_available_outlined
                : Icons.free_breakfast_outlined,
            size: 56,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 12),
          Text(
            isPast ? 'Нема задачи за овој ден' : 'Слободен ден 🎉',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500),
          ),
          const SizedBox(height: 6),
          Text(
            isPast
                ? 'Сите задачи биле завршени или префрлени.'
                : 'Нема закажани задачи за овој ден.',
            textAlign: TextAlign.center,
            style:
                TextStyle(fontSize: 12, color: Colors.grey.shade400),
          ),
        ],
      ),
    );
  }

  // ── Hour row ──────────────────────────────────────────────────────────────
  Widget _buildHourRow(BuildContext context, int hour,
      List<AcademicTask> tasks, bool isNow, bool isPast,
      TaskProvider provider) {
    final hourStr = '${hour.toString().padLeft(2, '0')}:00';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(
              hourStr,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isNow ? FontWeight.bold : FontWeight.normal,
                color: isNow
                    ? Colors.deepPurple
                    : isPast
                        ? Colors.grey.shade400
                        : Colors.grey.shade600,
              ),
            ),
          ),
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isNow
                      ? Colors.deepPurple
                      : isPast
                          ? Colors.grey.shade300
                          : Colors.deepPurple.withValues(alpha: 0.25),
                  border: isNow
                      ? Border.all(
                          color: Colors.deepPurple.shade200, width: 2)
                      : null,
                ),
              ),
              Expanded(
                child: Container(
                  width: 2,
                  color: isPast
                      ? Colors.grey.shade200
                      : Colors.deepPurple.withValues(alpha: 0.15),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: tasks.isEmpty
                  ? SizedBox(
                      height: isNow ? 28 : 22,
                      child: isNow
                          ? Container(
                              margin: const EdgeInsets.only(top: 2),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.deepPurple
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                '▶  Сега',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.deepPurple,
                                    fontWeight: FontWeight.bold),
                              ),
                            )
                          : null,
                    )
                  : Column(
                      children: tasks
                          .map((t) => _buildTaskTile(
                              context, t, isNow, isPast, provider))
                          .toList(),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Task tile ─────────────────────────────────────────────────────────────
  Widget _buildTaskTile(BuildContext context, AcademicTask task,
      bool isNow, bool isPast, TaskProvider provider) {
    final isDone = task.isCompleted;
    final color  = isDone ? Colors.green.shade400 : _complexityColor(task.complexity);
    final urgent = !isDone && task.urgencyScore >= 0.9;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showTaskDetail(context, task, provider),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDone
                  ? Colors.green.shade50
                  : isPast
                      ? Colors.grey.shade50
                      : isNow
                          ? Colors.deepPurple.shade50
                          : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDone
                    ? Colors.green.shade200
                    : urgent
                        ? Colors.red.shade300
                        : isNow
                            ? Colors.deepPurple.shade200
                            : isPast
                                ? Colors.grey.shade200
                                : color.withValues(alpha: 0.25),
                width: isDone || urgent || isNow ? 1.5 : 1,
              ),
              boxShadow: [
                BoxShadow(
                    color: color.withValues(alpha: isDone ? 0.06 : isPast ? 0.03 : 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2)),
              ],
            ),
            child: Row(
              children: [
                // Left color bar
                Container(
                  width: 4,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isDone
                        ? Colors.green.shade300
                        : isPast
                            ? Colors.grey.shade300
                            : color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            decoration: isDone
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            color: isDone
                                ? Colors.green.shade600
                                : isPast
                                    ? Colors.grey.shade500
                                    : Colors.black87),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.timer_outlined,
                              size: 11, color: Colors.grey.shade500),
                          const SizedBox(width: 3),
                          Text('${task.durationMinutes}мин',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade500)),
                          if (task.suggestedTimeSlot != null) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.schedule,
                                size: 11,
                                color: isDone
                                    ? Colors.green.shade400
                                    : isPast
                                        ? Colors.grey.shade400
                                        : Colors.deepPurple.shade300),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                task.suggestedTimeSlot!,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 11,
                                    color: isDone
                                        ? Colors.green.shade400
                                        : isPast
                                            ? Colors.grey.shade400
                                            : Colors.deepPurple.shade300),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                // Status badge
                if (isDone)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('✓ Готово',
                        style: TextStyle(
                            color: Colors.green,
                            fontSize: 9,
                            fontWeight: FontWeight.bold)),
                  )
                else if (urgent)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('ИТНО',
                        style: TextStyle(
                            color: Colors.red,
                            fontSize: 9,
                            fontWeight: FontWeight.bold)),
                  ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right,
                    size: 16, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Unscheduled ───────────────────────────────────────────────────────────
  Widget _buildUnscheduledSection(BuildContext context,
      List<AcademicTask> tasks, TaskProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Icon(Icons.pending_actions,
                  size: 16, color: Colors.grey.shade500),
              const SizedBox(width: 6),
              Text(
                'Без назначен час (${tasks.length})',
                style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        ...tasks.map((t) =>
            _buildTaskTile(context, t, false, false, provider)),
      ],
    );
  }

  // ── Task detail bottom sheet ──────────────────────────────────────────────
  void _showTaskDetail(
      BuildContext context, AcademicTask task, TaskProvider provider) {
    final color = _complexityColor(task.complexity);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2))),
            ),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(_complexityIcon(task.complexity),
                      color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(task.title,
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _detailRow(Icons.calendar_today,
                'Рок: ${task.deadline.day}.${task.deadline.month}.${task.deadline.year}'),
            if (task.scheduledDate != null)
              _detailRow(
                Icons.event,
                'Закажан ден: ${task.scheduledDate!.day}.${task.scheduledDate!.month}.${task.scheduledDate!.year}',
              ),
            if (task.suggestedTimeSlot != null)
              _detailRow(Icons.schedule,
                  'AI час: ${task.suggestedTimeSlot}'),
            _detailRow(Icons.timer_outlined,
                'Времетраење: ${task.durationMinutes} мин'),
            if (task.schedulingAdvice != null &&
                task.schedulingAdvice!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.smart_toy,
                        size: 14, color: Colors.deepPurple),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(task.schedulingAdvice!,
                          style: const TextStyle(
                              fontSize: 12,
                              color: Colors.deepPurple)),
                    ),
                  ],
                ),
              ),
            ],
            if (task.aiAdvice != null &&
                task.aiAdvice!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.lightbulb_outline,
                      size: 14, color: Colors.amber),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(task.aiAdvice!,
                        style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                            fontStyle: FontStyle.italic)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: Icon(task.isCompleted
                    ? Icons.undo
                    : Icons.check_circle_outline),
                label: Text(task.isCompleted
                    ? 'Врати назад (незавршена)'
                    : 'Означи како завршена'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: task.isCompleted
                      ? Colors.grey.shade600
                      : Colors.green.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final wasDone = task.isCompleted;
                  Navigator.pop(ctx);
                  await provider.toggleTaskCompletion(task.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(wasDone
                            ? "'${task.title}' е вратена во незавршени."
                            : "'${task.title}' е означена како завршена! ✅"),
                        backgroundColor: wasDone
                            ? Colors.grey.shade700
                            : Colors.green.shade700,
                      ),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(icon, size: 15, color: Colors.grey.shade500),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 13, color: Colors.grey.shade700)),
            ),
          ],
        ),
      );

  Color _complexityColor(TaskComplexity c) {
    switch (c) {
      case TaskComplexity.high:   return Colors.red;
      case TaskComplexity.medium: return Colors.orange;
      case TaskComplexity.low:    return Colors.green;
    }
  }

  IconData _complexityIcon(TaskComplexity c) {
    switch (c) {
      case TaskComplexity.high:   return Icons.bolt;
      case TaskComplexity.medium: return Icons.bar_chart;
      case TaskComplexity.low:    return Icons.check_circle_outline;
    }
  }
}
