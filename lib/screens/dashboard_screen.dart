import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../providers/task_provider.dart';
import '../models/notification_record.dart';
import 'daily_check_in_screen.dart';
import 'notifications_screen.dart';
import 'add_task_screen.dart';
import 'task_list_screen.dart';
import 'analytics_screen.dart';
import 'ai_optimized_tasks_screen.dart';
import 'completed_tasks_screen.dart';
import 'timetable_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final taskProvider   = Provider.of<TaskProvider>(context);
    final user           = FirebaseAuth.instance.currentUser;
    final completedCount = taskProvider.completedTasks.length;
    final pendingCount   = taskProvider.pendingTasks.length;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F4FB),
      appBar: AppBar(
        title: const Text(
          'CogniPlan AI',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // ── Bell with unread badge ──────────────────────────────────────
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                tooltip: 'Нотификации',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const NotificationsScreen()),
                ),
              ),
              if (taskProvider.unreadNotificationCount > 0)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: const BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${taskProvider.unreadNotificationCount > 9 ? '9+' : taskProvider.unreadNotificationCount}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Одјави се',
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Gradient header with greeting & mini stats ───────────────
            _buildTopHeader(user, pendingCount, completedCount),

            const SizedBox(height: 16),

            // ── Main AI button ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _buildMainAIButton(context),
            ),

            const SizedBox(height: 20),

            // ── Section label ─────────────────────────────────────────────
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Брз пристап',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4B5563)),
              ),
            ),
            const SizedBox(height: 12),

            // ── 3×2 menu grid ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 1.05,
                children: [
                  _menuCard(
                    context,
                    title:  'Внеси состојба',
                    icon:   Icons.fact_check_outlined,
                    color:  Colors.blue,
                    screen: const DailyCheckInScreen(),
                  ),
                  _menuCard(
                    context,
                    title:  'Нова задача',
                    icon:   Icons.add_task,
                    color:  Colors.green,
                    screen: const AddTaskScreen(),
                  ),
                  _menuCard(
                    context,
                    title:  'Дневен\nраспоред',
                    icon:   Icons.view_timeline_outlined,
                    color:  Colors.deepPurple,
                    screen: const TimetableScreen(),
                    badge:  pendingCount > 0 ? '$pendingCount' : null,
                  ),
                  _menuCard(
                    context,
                    title:  'Сите задачи',
                    icon:   Icons.list_alt_rounded,
                    color:  Colors.orange,
                    screen: const TaskListScreen(),
                  ),
                  _menuCard(
                    context,
                    title:  'Завршени\nзадачи',
                    icon:   Icons.task_alt,
                    color:  Colors.teal,
                    screen: const CompletedTasksScreen(),
                    badge:  completedCount > 0 ? '$completedCount ✓' : null,
                  ),
                  _menuCard(
                    context,
                    title:  'Аналитика',
                    icon:   Icons.bar_chart_rounded,
                    color:  Colors.indigo,
                    screen: const AnalyticsScreen(),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }

  // ── Gradient header ───────────────────────────────────────────────────────
  // Uses userChanges() so displayName updates are picked up immediately
  Widget _buildTopHeader(User? _ignored, int pending, int completed) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius:
        BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Reactive name: listens for every Auth user-profile change ──
          StreamBuilder<User?>(
            stream: FirebaseAuth.instance.userChanges(),
            builder: (context, authSnap) {
              final liveUser = authSnap.data;
              final authName = liveUser?.displayName?.trim() ?? '';

              // displayName already set — show it immediately
              if (authName.isNotEmpty) return _greeting(authName);

              // Fall back to Firestore profile (in case user was
              // registered before displayName was wired up)
              if (liveUser == null) return _greeting('Студент');
              return FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('users')
                    .doc(liveUser.uid)
                    .get(),
                builder: (ctx, snap) {
                  String name = '';
                  if (snap.hasData && snap.data != null && snap.data!.exists) {
                    name = ((snap.data!.data() as Map<String, dynamic>?)?['name']
                    as String? ?? '').trim();
                  }
                  // If Firestore also has the name, back-fill Auth so
                  // next cold-start skips the Firestore round-trip
                  if (name.isNotEmpty &&
                      (liveUser.displayName == null ||
                          liveUser.displayName!.isEmpty)) {
                    liveUser.updateDisplayName(name);
                  }
                  return _greeting(name.isNotEmpty ? name : 'Студент');
                },
              );
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _headerStat(Icons.pending_actions, '$pending',   'Активни'),
              const SizedBox(width: 12),
              _headerStat(Icons.check_circle,    '$completed', 'Завршени'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _greeting(String name) {
    final hour  = DateTime.now().hour;
    final greet = hour < 12
        ? 'Добро утро'
        : hour < 18
        ? 'Добар ден'
        : 'Добра вечер';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$greet, $name! 👋',
          style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text(
          'Твојот AI академски асистент е подготвен.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    );
  }

  Widget _headerStat(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 16),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)),
              Text(label,
                  style: const TextStyle(
                      color: Colors.white60, fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }

  // ── Streak banner ─────────────────────────────────────────────────────────
  Widget _buildStreakBanner(TaskProvider provider) {
    final streak  = provider.currentStreak;
    final longest = provider.longestStreak;
    final isHot   = streak >= 7;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isHot
              ? [const Color(0xFFEA580C), const Color(0xFF9A3412)]
              : [const Color(0xFFF97316), const Color(0xFFEA580C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Text(
            isHot ? '🔥' : '⚡',
            style: const TextStyle(fontSize: 34),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  streak == 1
                      ? 'Честитки, доби поен за денес!'
                      : 'Браво! $streak дена со решени задачи!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  streak == 1
                      ? 'Ако продолжиш и утре, серијата расте! 💪'
                      : streak >= 7
                      ? 'Неверојатен напредок — задржи го темпото!'
                      : 'Реши задача и утре и додај уште еден поен!',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              Text(
                '🏆',
                style: const TextStyle(fontSize: 18),
              ),
              Text(
                '$longest',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'серија',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── AI schedule button ────────────────────────────────────────────────────
  Widget _buildMainAIButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 18),
          backgroundColor: Colors.deepPurple,
          foregroundColor: Colors.white,
          elevation: 6,
          shadowColor: Colors.deepPurple.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => const AIOptimizedTasksScreen()),
        ),
        icon: const Icon(Icons.auto_awesome, size: 26),
        label: const Text(
          'AI ЗАДАЧИ ЗА ДЕНЕС',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  // ── Menu card ─────────────────────────────────────────────────────────────
  Widget _menuCard(
      BuildContext context, {
        required String title,
        required IconData icon,
        required Color color,
        required Widget screen,
        String? badge,
      }) {
    return Card(
      elevation: 2,
      shadowColor: color.withValues(alpha: 0.18),
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      child: InkWell(
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => screen)),
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        shape: BoxShape.circle),
                    child: Icon(icon, size: 26, color: color),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badge,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

}