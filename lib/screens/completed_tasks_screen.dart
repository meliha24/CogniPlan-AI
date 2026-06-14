import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/task_provider.dart';
import '../models/task_model.dart';

class CompletedTasksScreen extends StatelessWidget {
  const CompletedTasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final taskProvider = Provider.of<TaskProvider>(context);
    final completed = taskProvider.completedTasks;

    // Group by date
    final Map<String, List<AcademicTask>> grouped = {};
    for (final task in completed) {
      final dateKey = task.completedAt != null
          ? DateFormat('dd.MM.yyyy').format(task.completedAt!)
          : 'Непознат датум';
      grouped.putIfAbsent(dateKey, () => []).add(task);
    }
    final sortedDates = grouped.keys.toList()
      ..sort((a, b) => b.compareTo(a)); // newest first

    // ── Stats — use actualMinutes when available, fall back to durationMinutes
    final totalMinutes = completed.fold<int>(
        0, (sum, t) => sum + (t.actualMinutes ?? t.durationMinutes));
    final totalHours  = totalMinutes ~/ 60;
    final remMinutes  = totalMinutes % 60;
    final streak      = taskProvider.currentStreak;
    // How many tasks have been manually timed
    final editedCount = completed.where((t) => t.actualMinutes != null).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Завршени задачи'),
        centerTitle: true,
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: completed.isEmpty
          ? _buildEmptyState(context)
          : Column(
        children: [
          // ── Stats header ─────────────────────────────────────────
          _buildStatsHeader(
            completed.length,
            totalHours,
            remMinutes,
            streak,
            editedCount,
            completed.length,
          ),

          // ── Task list grouped by date ─────────────────────────────
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: sortedDates.length,
              itemBuilder: (context, i) {
                final date  = sortedDates[i];
                final tasks = grouped[date]!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildDateHeader(date, tasks.length),
                    ...tasks.map((t) =>
                        _buildTaskCard(context, t, taskProvider)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Stats ribbon ──────────────────────────────────────────────────────────
  Widget _buildStatsHeader(int count, int hours, int minutes, int streak,
      int editedCount, int totalCount) {
    final timeLabel = hours > 0 ? '${hours}ч ${minutes}м' : '${minutes}м';
    // Subtitle: show whether time is fully accurate or partly estimated
    final timeSubtitle = editedCount == totalCount
        ? 'Вложено'
        : editedCount == 0
        ? 'Проценето'
        : 'Вложено*';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF2E7D32), Color(0xFF43A047)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _statItem(Icons.task_alt, '$count', 'Завршени'),
              _statDivider(),
              _statItem(Icons.timer_outlined, timeLabel, timeSubtitle),
              _statDivider(),
              _statItem(Icons.local_fire_department, '$streak', 'Ден стрик'),
            ],
          ),
          if (editedCount < totalCount && editedCount > 0) ...[
            const SizedBox(height: 8),
            Text(
              '* $editedCount/${totalCount} задачи со вистинско време',
              style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 11,
                  fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statItem(IconData icon, String value, String label) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white70, size: 22),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold)),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }

  Widget _statDivider() =>
      Container(height: 40, width: 1, color: Colors.white24);

  // ── Date group header ─────────────────────────────────────────────────────
  Widget _buildDateHeader(String date, int count) {
    final isToday =
        date == DateFormat('dd.MM.yyyy').format(DateTime.now());
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: isToday
                  ? Colors.green.shade100
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: isToday
                      ? Colors.green.shade400
                      : Colors.grey.shade300),
            ),
            child: Text(
              isToday ? 'Денес  •  $count' : '$date  •  $count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isToday
                    ? Colors.green.shade800
                    : Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Per-task card ─────────────────────────────────────────────────────────
  Widget _buildTaskCard(
      BuildContext context, AcademicTask task, TaskProvider provider) {
    final complexityColor = _complexityColor(task.complexity);
    final complexityIcon  = _complexityIcon(task.complexity);
    final hasActual       = task.actualMinutes != null;
    final displayMinutes  = task.actualMinutes ?? task.durationMinutes;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              backgroundColor:
              complexityColor.withValues(alpha: 0.12),
              child: Icon(complexityIcon,
                  color: complexityColor, size: 20),
            ),
            const Positioned(
              bottom: -2,
              right: -2,
              child: CircleAvatar(
                radius: 9,
                backgroundColor: Colors.white,
                child: Icon(Icons.check_circle,
                    color: Colors.green, size: 16),
              ),
            ),
          ],
        ),
        title: Text(
          task.title,
          style: const TextStyle(
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.lineThrough,
              color: Colors.grey),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              // Actual or estimated time chip
              _miniChip(
                hasActual ? Icons.edit_calendar : Icons.timer_outlined,
                hasActual
                    ? '$displayMinutes мин (вистинско)'
                    : '$displayMinutes мин (проценето)',
                hasActual ? Colors.green.shade700 : Colors.blueGrey,
              ),
              if (task.suggestedTimeSlot != null)
                _miniChip(Icons.schedule, task.suggestedTimeSlot!,
                    Colors.deepPurple),
            ],
          ),
        ),
        // ── Trailing: edit time + undo ──────────────────────────────────
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Edit actual time button
            Tooltip(
              message: 'Уреди вистинско време',
              child: IconButton(
                icon: Icon(
                  Icons.access_time_filled,
                  color: hasActual
                      ? Colors.green.shade600
                      : Colors.grey.shade400,
                  size: 22,
                ),
                onPressed: () =>
                    _showEditTimeDialog(context, task, provider),
              ),
            ),
            // Undo completion button
            Tooltip(
              message: 'Откажи завршување',
              child: IconButton(
                icon: const Icon(Icons.undo_rounded,
                    color: Colors.orange),
                onPressed: () async {
                  await provider.toggleTaskCompletion(task.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                        Text('Задачата е вратена во активни.'),
                        backgroundColor: Colors.orange,
                        duration: Duration(seconds: 2),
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

  // ── Edit time dialog ──────────────────────────────────────────────────────
  void _showEditTimeDialog(
      BuildContext context, AcademicTask task, TaskProvider provider) {
    final controller = TextEditingController(
      text: '${task.actualMinutes ?? task.durationMinutes}',
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.access_time_filled,
                  color: Colors.green.shade700, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Вистинско време',
                    style: TextStyle(fontSize: 17)),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.title,
                style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.black87),
              ),
              const SizedBox(height: 4),
              Text(
                'AI проценка: ${task.durationMinutes} мин',
                style: TextStyle(
                    fontSize: 12, color: Colors.grey.shade500),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Колку минути всушност?',
                  suffixText: 'мин',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                        color: Colors.green.shade700, width: 2),
                  ),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 10),
              // Quick-pick buttons
              Wrap(
                spacing: 8,
                children: [15, 30, 45, 60, 90, 120].map((mins) {
                  return ActionChip(
                    label: Text('$mins мин'),
                    backgroundColor: Colors.green.shade50,
                    labelStyle: TextStyle(
                        color: Colors.green.shade800, fontSize: 12),
                    onPressed: () =>
                    controller.text = '$mins',
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Откажи'),
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.save, size: 16),
              label: const Text('Зачувај'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                final mins = int.tryParse(controller.text.trim());
                if (mins != null && mins > 0) {
                  await provider.updateActualMinutes(task.id, mins);
                  if (ctx.mounted) Navigator.pop(ctx);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniChip(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(label,
            style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w500)),
      ],
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────────
  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.emoji_events_outlined,
              size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text('Сè уште нема завршени задачи',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade500)),
          const SizedBox(height: 8),
          Text(
            'Кога ќе завршиш задача,\nовде ќе се прикаже твојот напредок!',
            textAlign: TextAlign.center,
            style:
            TextStyle(fontSize: 13, color: Colors.grey.shade400),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Назад кон задачите'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  Color _complexityColor(TaskComplexity c) {
    switch (c) {
      case TaskComplexity.high:
        return Colors.red;
      case TaskComplexity.medium:
        return Colors.orange;
      case TaskComplexity.low:
        return Colors.green;
    }
  }

  IconData _complexityIcon(TaskComplexity c) {
    switch (c) {
      case TaskComplexity.high:
        return Icons.bolt;
      case TaskComplexity.medium:
        return Icons.bar_chart;
      case TaskComplexity.low:
        return Icons.check_circle_outline;
    }
  }

}