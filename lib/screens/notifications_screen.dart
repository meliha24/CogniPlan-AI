import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/task_provider.dart';
import '../models/notification_record.dart';
import 'task_list_screen.dart';
import 'timetable_screen.dart';
import 'ai_optimized_tasks_screen.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TaskProvider>(context);

    // Combine manual in-app notifications + computed upcoming reminders.
    // De-duplicate by id so manual test records don't clash with computed ones.
    final upcoming = provider.upcomingReminders;
    final manual   = provider.inAppNotifications;

    final upcomingIds = upcoming.map((r) => r.id).toSet();
    final all = [
      ...manual.where((r) => !upcomingIds.contains(r.id)),
      ...upcoming,
    ]..sort((a, b) {
      // Sort by importance first, then by time (soonest first)
      final pa = _priority(a.type);
      final pb = _priority(b.type);
      if (pa != pb) return pa.compareTo(pb);
      return a.scheduledFor.compareTo(b.scheduledFor);
    });

    final sent    = all.where((r) => r.isSent).toList();
    final pending = all.where((r) => !r.isSent).toList();

    // Mark all as read when opening the screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      provider.markAllNotificationsRead();
    });

    return Scaffold(
      backgroundColor: const Color(0xFFF6F4FB),
      appBar: AppBar(
        title: const Text('Нотификации'),
        centerTitle: true,
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (manual.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Избриши историјат',
              onPressed: () => _confirmClear(context, provider),
            ),
        ],
      ),
      body: (sent.isEmpty && pending.isEmpty)
          ? _buildEmptyState(context)
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                if (pending.isNotEmpty) ...[
                  _sectionHeader('Претстојни потсетници', Icons.schedule,
                      Colors.deepPurple),
                  ...pending.map((r) => _notifCard(r, provider, context)),
                  const SizedBox(height: 8),
                ],
                if (sent.isNotEmpty) ...[
                  _sectionHeader('Испратени', Icons.check_circle_outline,
                      Colors.green.shade700),
                  ...sent.map((r) => _notifCard(r, provider, context)),
                ],
              ],
            ),
    );
  }

  // ── Section label ─────────────────────────────────────────────────────────
  Widget _sectionHeader(String label, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  // ── Notification card ─────────────────────────────────────────────────────
  Widget _notifCard(NotificationRecord r, TaskProvider provider,
      BuildContext context) {
    final sent      = r.isSent;
    final color     = _typeColor(r.type);
    final icon      = _typeIcon(r.type);
    final timeLabel = sent
        ? DateFormat('dd.MM.yyyy  HH:mm').format(r.scheduledFor)
        : _relativeLabel(r.scheduledFor);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      decoration: BoxDecoration(
        color: sent ? Colors.white : const Color(0xFFF3F0FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: sent ? Colors.grey.shade200 : color.withValues(alpha: 0.35),
          width: sent ? 1 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: () => _navigateToTask(context, r),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: color.withValues(alpha: sent ? 0.08 : 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icon,
              color: sent ? color.withValues(alpha: 0.5) : color, size: 20),
        ),
        title: Text(
          r.title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
            color: sent ? Colors.grey.shade600 : Colors.black87,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              r.body,
              style: TextStyle(
                fontSize: 12,
                color: sent ? Colors.grey.shade400 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  sent ? Icons.check_circle : Icons.access_time_outlined,
                  size: 11,
                  color: sent ? Colors.green.shade400 : Colors.deepPurple,
                ),
                const SizedBox(width: 4),
                Text(
                  timeLabel,
                  style: TextStyle(
                    fontSize: 11,
                    color: sent ? Colors.green.shade400 : Colors.deepPurple,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    r.typeLabel,
                    style: TextStyle(
                      fontSize: 10,
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        // ── Delete button ─────────────────────────────────────────────────
        trailing: IconButton(
          icon: Icon(Icons.delete_outline,
              color: Colors.grey.shade400, size: 20),
          tooltip: 'Избриши',
          onPressed: () => provider.removeNotification(r.id),
        ),
      ),
    );
  }

  // ── Navigate to the relevant screen when a notification is tapped ─────────
  void _navigateToTask(BuildContext context, NotificationRecord r) {
    Widget destination;
    switch (r.type) {
      case NotificationRecordType.todayTask:
      case NotificationRecordType.preTask:
        // These are time-specific — show today's timetable
        destination = const TimetableScreen();
        break;
      case NotificationRecordType.deadline:
        // Show the full task list so the user can find the task
        destination = const TaskListScreen();
        break;
      case NotificationRecordType.morning:
        // Morning report → AI tasks for today
        destination = const AIOptimizedTasksScreen();
        break;
      case NotificationRecordType.evening:
        // Evening summary → full task list
        destination = const TaskListScreen();
        break;
      case NotificationRecordType.test:
        // Test notification — nothing to navigate to
        return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => destination));
  }

  // ── Empty state ───────────────────────────────────────────────────────────
  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.notifications_none_outlined,
              size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'Нема нотификации',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade500),
          ),
          const SizedBox(height: 8),
          Text(
            'Овде ќе видиш потсетници за\nтвоите задачи и рокови.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Назад'),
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

  // ── Clear confirmation ────────────────────────────────────────────────────
  void _confirmClear(BuildContext context, TaskProvider provider) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Избриши историјат'),
        content: const Text(
            'Сакаш ли да ги избришеш сите испратени нотификации?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Откажи'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              provider.clearInAppNotifications();
              Navigator.pop(ctx);
            },
            child: const Text('Избриши'),
          ),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Lower number = higher priority (appears first in the list)
  int _priority(NotificationRecordType t) {
    switch (t) {
      case NotificationRecordType.deadline:   return 1; // рок — највисок приоритет
      case NotificationRecordType.preTask:    return 2; // 15 мин пред задача
      case NotificationRecordType.todayTask:  return 3; // денешна задача
      case NotificationRecordType.morning:    return 4; // утринска порака
      case NotificationRecordType.evening:    return 5; // вечерна порака
      case NotificationRecordType.test:       return 6; // тест — последен
    }
  }

  Color _typeColor(NotificationRecordType t) {
    switch (t) {
      case NotificationRecordType.test:
        return Colors.deepPurple;
      case NotificationRecordType.deadline:
        return Colors.red.shade600;
      case NotificationRecordType.todayTask:
        return Colors.blue.shade700;
      case NotificationRecordType.preTask:
        return Colors.orange.shade700;
      case NotificationRecordType.evening:
        return Colors.indigo;
      case NotificationRecordType.morning:
        return Colors.amber.shade800;
    }
  }

  IconData _typeIcon(NotificationRecordType t) {
    switch (t) {
      case NotificationRecordType.test:
        return Icons.notifications_active_outlined;
      case NotificationRecordType.deadline:
        return Icons.timer_outlined;
      case NotificationRecordType.todayTask:
        return Icons.menu_book_outlined;
      case NotificationRecordType.preTask:
        return Icons.alarm_outlined;
      case NotificationRecordType.evening:
        return Icons.nightlight_round;
      case NotificationRecordType.morning:
        return Icons.wb_sunny_outlined;
    }
  }

  String _relativeLabel(DateTime dt) {
    final diff = dt.difference(DateTime.now());
    if (diff.inMinutes < 1)  return 'За момент';
    if (diff.inMinutes < 60) return 'За ${diff.inMinutes} мин';
    if (diff.inHours < 24)   return 'За ${diff.inHours} час${diff.inHours == 1 ? '' : 'а'}';
    final days = diff.inDays;
    return 'За $days ден${days == 1 ? '' : 'а'}';
  }
}
