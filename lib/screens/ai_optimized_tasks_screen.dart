import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/task_provider.dart';
import '../models/task_model.dart';

// ── Rest-break activity suggestions ───────────────────────────────────────────
const List<String> _relaxActivities = [
  '🚶 Прошетај 10 мин надвор или низ ходникот',
  '💧 Напиј голема чаша вода и истегни се',
  '🧘 5 длабоки вдишувања: 4 сек вдиши → 4 задржи → 4 издиши',
  '👀 20-20-20: гледај 20 сек нешто на 20 чекори далеку',
  '🎵 Слушај 1 омилена песна додека се истегнуваш',
  '📝 Запиши 3 работи кои добро ти одат денес',
  '🌿 Погледни низ прозорец 5 мин — без мисли за задачата',
  '☕ Направи кафе/чај и пиј го полека без екран',
  '🤸 10 скокови или кратко истегнување на вратот и рамената',
  '😌 Затвори очи 2 мин и ментално сумирај што направи',
];

// ── Time-slot helpers ──────────────────────────────────────────────────────────
int? _slotStartMin(String? slot) {
  if (slot == null || slot.isEmpty) return null;
  try {
    final p = slot.split(RegExp(r'[–\-]'));
    final t = p[0].trim().split(':');
    return int.parse(t[0]) * 60 + int.parse(t[1]);
  } catch (_) { return null; }
}

int? _slotEndMin(String? slot) {
  if (slot == null || slot.isEmpty) return null;
  try {
    final p = slot.split(RegExp(r'[–\-]'));
    final t = p[1].trim().split(':');
    return int.parse(t[0]) * 60 + int.parse(t[1]);
  } catch (_) { return null; }
}

String _minToTime(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

// ── List-item types ────────────────────────────────────────────────────────────
class _TaskItem {
  final AcademicTask task;
  final int rank;
  const _TaskItem(this.task, this.rank);
}

class _BreakItem {
  final int gapMinutes;
  final int activityIndex;
  final String fromTime;
  final String toTime;
  const _BreakItem({
    required this.gapMinutes,
    required this.activityIndex,
    required this.fromTime,
    required this.toTime,
  });
}

// ── Main screen ────────────────────────────────────────────────────────────────
class AIOptimizedTasksScreen extends StatelessWidget {
  const AIOptimizedTasksScreen({super.key});

  /// Sort tasks by start time and interleave rest-break items.
  List<Object> _buildItems(List<AcademicTask> tasks) {
    final sorted = [...tasks]..sort((a, b) {
      final ta = _slotStartMin(a.suggestedTimeSlot);
      final tb = _slotStartMin(b.suggestedTimeSlot);
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return ta.compareTo(tb);
    });

    final items = <Object>[];
    int rankCounter = 1;
    int breakIdx    = 0;

    for (int i = 0; i < sorted.length; i++) {
      items.add(_TaskItem(sorted[i], rankCounter++));
      if (i < sorted.length - 1) {
        final endMin  = _slotEndMin(sorted[i].suggestedTimeSlot);
        final nextMin = _slotStartMin(sorted[i + 1].suggestedTimeSlot);
        if (endMin != null && nextMin != null && nextMin > endMin) {
          items.add(_BreakItem(
            gapMinutes:    nextMin - endMin,
            activityIndex: breakIdx++ % _relaxActivities.length,
            fromTime: _minToTime(endMin),
            toTime:   _minToTime(nextMin),
          ));
        }
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final provider    = Provider.of<TaskProvider>(context);
    final tasks       = provider.cognitivelyFilteredTasksForToday;
    final overCap     = provider.overCapacityTasksForToday;
    final capacityPct = (provider.userEnergy * 100).toInt();
    final totalMin    = tasks.fold<int>(0, (s, t) => s + t.durationMinutes);
    final items       = _buildItems(tasks);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F4FB),
      appBar: AppBar(
        title: const Text('AI Задачи за денес'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [

          // ── Capacity header ──────────────────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome, color: Colors.white70, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Когнитивен капацитет: $capacityPct%',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const Spacer(),
                    if (tasks.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${tasks.length} задачи · ${totalMin ~/ 60}ч ${totalMin % 60}м',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 11,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: provider.userEnergy,
                    backgroundColor: Colors.white24,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      capacityPct >= 60
                          ? Colors.greenAccent
                          : capacityPct >= 35
                          ? Colors.orangeAccent
                          : Colors.redAccent,
                    ),
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _capacityMessage(capacityPct),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14, height: 1.4),
                ),
              ],
            ),
          ),

          // ── Task list + over-capacity section ────────────────────────────
          Expanded(
            child: tasks.isEmpty && overCap.isEmpty
                ? _buildEmptyState(context)
                : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              children: [
                // Filtered tasks with breaks
                ...List.generate(items.length, (i) {
                  final item = items[i];
                  if (item is _TaskItem)  return _TaskCard(task: item.task, rank: item.rank);
                  if (item is _BreakItem) return _BreakCard(brk: item);
                  return const SizedBox.shrink();
                }),

                // Over-capacity section
                if (overCap.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _OverCapacitySection(tasks: overCap),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _capacityMessage(int pct) {
    if (pct >= 70) return '🚀 Одличен ден за тешки задачи! Искористи го максимумот.';
    if (pct >= 50) return '👍 Добар капацитет. Справи се со средно сложените задачи.';
    if (pct >= 30) return '😐 Умерен капацитет. Фокусирај се на лесни задачи прво.';
    return '😴 Низок капацитет. Одмори и направи само најнужното.';
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_outline,
              size: 72, color: Colors.deepPurple.shade200),
          const SizedBox(height: 16),
          const Text(
            'Нема задачи за денес!',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold,
                color: Colors.deepPurple),
          ),
          const SizedBox(height: 8),
          const Text(
            'Додај нова задача и AI ќе ја распореди.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Назад на почетна'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Rest break card ────────────────────────────────────────────────────────────
class _BreakCard extends StatelessWidget {
  final _BreakItem brk;
  const _BreakCard({required this.brk});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.teal.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: Colors.teal.shade100, shape: BoxShape.circle),
            child: const Icon(Icons.self_improvement, color: Colors.teal, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '☕ Пауза  ${brk.fromTime} – ${brk.toTime}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.bold,
                          color: Colors.teal),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                          color: Colors.teal.shade100,
                          borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        '${brk.gapMinutes} мин',
                        style: const TextStyle(
                            fontSize: 10, color: Colors.teal,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _relaxActivities[brk.activityIndex],
                  style: const TextStyle(
                      fontSize: 13, color: Colors.black87, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Individual task card ───────────────────────────────────────────────────────
class _TaskCard extends StatelessWidget {
  final AcademicTask task;
  final int rank;
  const _TaskCard({required this.task, required this.rank});

  @override
  Widget build(BuildContext context) {
    final provider        = Provider.of<TaskProvider>(context);
    final complexityColor = _complexityColor(task.complexity);
    final complexityLabel = _complexityLabel(task.complexity);
    final isForced        = provider.isForcedToday(task.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isForced
                ? Colors.orange.shade300
                : task.isCompleted
                    ? Colors.green.shade200
                    : Colors.deepPurple.shade100,
            width: isForced ? 1.5 : 1),
        boxShadow: [
          BoxShadow(
              color: Colors.deepPurple.withValues(alpha: 0.07),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          // Forced badge strip
          if (isForced)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      size: 13, color: Colors.orange),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Рачно додадена — надвор од когнитивен капацитет',
                      style: TextStyle(fontSize: 10, color: Colors.orange),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => provider.removeForceInclude(task.id),
                    child: const Icon(Icons.close,
                        size: 15, color: Colors.orange),
                  ),
                ],
              ),
            ),
          ListTile(
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: CircleAvatar(
          backgroundColor: task.isCompleted
              ? Colors.green.shade100
              : Colors.deepPurple.shade50,
          child: task.isCompleted
              ? const Icon(Icons.check, color: Colors.green, size: 20)
              : Text(
            '$rank',
            style: const TextStyle(
                color: Colors.deepPurple, fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(
          task.title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
            color: task.isCompleted ? Colors.grey : Colors.black87,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _chip(complexityLabel, complexityColor),
              _chip('${task.durationMinutes} мин', Colors.indigo),
              if (task.suggestedTimeSlot != null &&
                  task.suggestedTimeSlot!.isNotEmpty)
                _chip(task.suggestedTimeSlot!, Colors.deepPurple),
            ],
          ),
        ),
        trailing: Checkbox(
          value: task.isCompleted,
          activeColor: Colors.green,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6)),
          onChanged: (_) async {
            final wasCompleted = task.isCompleted;
            final streakDay = await provider.toggleTaskCompletion(task.id);
            if (context.mounted) {
              if (!wasCompleted && streakDay > 0) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Row(
                    children: [
                      const Text('🔥 ', style: TextStyle(fontSize: 20)),
                      Expanded(
                        child: Text(
                          streakDay == 1
                              ? '✅ Завршена! Почна серија — продолжи утре!'
                              : '✅ Завршена! $streakDay дена по ред!',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  duration: const Duration(seconds: 3),
                  backgroundColor: Colors.deepOrange,
                ));
              } else {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(wasCompleted
                      ? '↩ Задачата е означена како незавршена.'
                      : '✅ Задачата е завршена!'),
                  duration: const Duration(seconds: 2),
                  backgroundColor: wasCompleted ? Colors.orange : Colors.green,
                ));
              }
            }
          },
        ),
        onTap: () => _showDetails(context, task),
      ),
        ],
      ),
    );
  }

  void _showDetails(BuildContext context, AcademicTask task) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(task.title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (task.suggestedDay != null && task.suggestedDay!.isNotEmpty)
              _detailRow(Icons.today, 'Препорачан ден', task.suggestedDay!),
            if (task.suggestedTimeSlot != null &&
                task.suggestedTimeSlot!.isNotEmpty)
              _detailRow(Icons.access_time, 'Временски прозор',
                  task.suggestedTimeSlot!),
            _detailRow(Icons.timer, 'Времетраење',
                '${task.durationMinutes} минути'),
            if (task.schedulingAdvice != null &&
                task.schedulingAdvice!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: Colors.deepPurple.shade50,
                    borderRadius: BorderRadius.circular(10)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.schedule,
                        size: 16, color: Colors.deepPurple),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(task.schedulingAdvice!,
                            style: const TextStyle(
                                fontSize: 13, color: Colors.black87))),
                  ],
                ),
              ),
            ],
            if (task.aiAdvice != null && task.aiAdvice!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline,
                      size: 16, color: Colors.amber),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(task.aiAdvice!,
                          style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black54,
                              fontStyle: FontStyle.italic))),
                ],
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon,
              size: 16,
              color: Colors.deepPurple.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Text('$label: ',
              style: const TextStyle(fontSize: 13, color: Colors.black54)),
          Flexible(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.deepPurple))),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }

  Color _complexityColor(TaskComplexity c) {
    switch (c) {
      case TaskComplexity.high:   return Colors.red;
      case TaskComplexity.medium: return Colors.orange;
      case TaskComplexity.low:    return Colors.green;
    }
  }

  String _complexityLabel(TaskComplexity c) {
    switch (c) {
      case TaskComplexity.high:   return 'Висока 🔴';
      case TaskComplexity.medium: return 'Средна 🟡';
      case TaskComplexity.low:    return 'Ниска 🟢';
    }
  }
}

// ── Over-capacity collapsible section ─────────────────────────────────────────
class _OverCapacitySection extends StatefulWidget {
  final List<AcademicTask> tasks;
  const _OverCapacitySection({required this.tasks});

  @override
  State<_OverCapacitySection> createState() => _OverCapacitySectionState();
}

class _OverCapacitySectionState extends State<_OverCapacitySection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header tap to expand
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(
              children: [
                const Icon(Icons.battery_alert, color: Colors.orange, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Надвор од капацитет (${widget.tasks.length})',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.orange),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Овие задачи ја надминуваат твојата енергија за денес. Распоредени се за наредни денови.',
                        style: TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  color: Colors.orange,
                ),
              ],
            ),
          ),
        ),
        // Collapsed task list
        if (_expanded) ...[
          const SizedBox(height: 8),
          ...widget.tasks.map((task) => _OverCapacityTaskRow(task: task)),
        ],
      ],
    );
  }
}

class _OverCapacityTaskRow extends StatelessWidget {
  final AcademicTask task;
  const _OverCapacityTaskRow({required this.task});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TaskProvider>(context, listen: false);
    final c = task.complexity == TaskComplexity.high
        ? Colors.red
        : task.complexity == TaskComplexity.medium
            ? Colors.orange
            : Colors.green;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 4, height: 36,
            decoration: BoxDecoration(
                color: c, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: Colors.grey.shade700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(Icons.timer_outlined, size: 11, color: Colors.grey.shade500),
                    const SizedBox(width: 3),
                    Text('${task.durationMinutes} мин',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    const SizedBox(width: 8),
                    Icon(Icons.calendar_today_outlined,
                        size: 11, color: Colors.grey.shade500),
                    const SizedBox(width: 3),
                    Text('рок: ${task.deadline.day}.${task.deadline.month}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                  ],
                ),
              ],
            ),
          ),
          // Add to today button
          GestureDetector(
            onTap: () {
              provider.forceIncludeToday(task.id);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '✅ „${task.title}" е додадена во денешниот план.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  backgroundColor: Colors.deepPurple,
                  duration: const Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.deepPurple,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, color: Colors.white, size: 15),
                  SizedBox(width: 4),
                  Text('Додај',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}