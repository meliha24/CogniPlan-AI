import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/task_provider.dart';
import '../models/task_model.dart';
import 'add_task_screen.dart';

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TaskProvider>(context);
    final allTasks  = provider.tasks..sort((a, b) => a.deadline.compareTo(b.deadline));
    final active    = provider.pendingTasks..sort((a, b) => a.deadline.compareTo(b.deadline));
    final done      = provider.completedTasks..sort((a, b) => a.deadline.compareTo(b.deadline));

    return Scaffold(
      backgroundColor: const Color(0xFFF6F4FB),
      appBar: AppBar(
        title: const Text('Задачи'),
        centerTitle: true,
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: [
            Tab(text: 'Сите (${allTasks.length})'),
            Tab(text: 'Активни (${active.length})'),
            Tab(text: 'Завршени (${done.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildList(
            context, allTasks, provider,
            emptyMsg: 'Нема додадени задачи.\nДодај нова со копчето подолу.',
            isDone: false,
          ),
          _buildList(
            context, active, provider,
            emptyMsg: 'Нема активни задачи.\nСите се завршени — одлична работа! 🎉',
            isDone: false,
          ),
          _buildList(
            context, done, provider,
            emptyMsg: 'Сè уште нема завршени задачи.\nЗавршувај задачи за да го следиш напредокот!',
            isDone: true,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_task),
        label: const Text('Нова задача'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddTaskScreen()),
        ),
      ),
    );
  }

  Future<void> _editDeadline(
      BuildContext context, AcademicTask task, TaskProvider provider) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: task.deadline.isBefore(DateTime.now())
          ? DateTime.now()
          : task.deadline,
      firstDate: DateTime.now(),
      lastDate: DateTime(2030),
      helpText: 'Избери нов краен рок',
      confirmText: 'Зачувај',
      cancelText: 'Откажи',
    );
    if (picked == null) return;
    await provider.updateDeadline(task.id, picked);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '📅 Рокот е сменет на ${DateFormat('dd.MM.yyyy').format(picked)}'),
          backgroundColor: Colors.blueGrey.shade700,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildList(
      BuildContext context,
      List<AcademicTask> tasks,
      TaskProvider provider, {
        required String emptyMsg,
        required bool isDone,
      }) {
    if (tasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isDone
                    ? Icons.emoji_events_outlined
                    : Icons.inbox_outlined,
                size: 64,
                color: Colors.grey.shade300,
              ),
              const SizedBox(height: 16),
              Text(
                emptyMsg,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14, color: Colors.grey.shade500, height: 1.5),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      itemCount: tasks.length,
      itemBuilder: (context, index) {
        final task = tasks[index];
        return _buildTaskCard(context, task, provider, isDone: isDone);
      },
    );
  }

  Widget _buildTaskCard(
      BuildContext context,
      AcademicTask task,
      TaskProvider provider, {
        required bool isDone,
      }) {
    final complexityColor = _complexityColor(task.complexity);

    return Dismissible(
      key: Key(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.red.shade400,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 28),
      ),
      confirmDismiss: (_) async {
        return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Избриши задача'),
            content: Text(
                'Сигурно сакаш да ја избришеш "${task.title}"?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Откажи'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Избриши',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
      },
      onDismissed: (_) async {
        await provider.deleteTask(task.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('"${task.title}" е избришана.'),
              backgroundColor: Colors.red.shade700,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: task.isCompleted
                  ? Colors.green.shade200
                  : complexityColor.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2)),
          ],
        ),
        child: ListTile(
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: GestureDetector(
            onTap: () async {
              final wasCompleted = task.isCompleted;
              final streakDay = await provider.toggleTaskCompletion(task.id);
              if (context.mounted) {
                if (!wasCompleted && streakDay > 0) {
                  // Task just completed AND streak grew → celebrate!
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          const Text('🔥 ', style: TextStyle(fontSize: 20)),
                          Expanded(
                            child: Text(
                              streakDay == 1
                                  ? '✅ Завршена! Почна серија — продолжи утре!'
                                  : '✅ Завршена! $streakDay дена по ред! Браво!',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      backgroundColor: Colors.deepOrange,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(wasCompleted
                          ? '↩ Задачата е вратена во активни.'
                          : '✅ "${task.title}" е завршена!'),
                      backgroundColor: wasCompleted ? Colors.orange : Colors.green,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              }
            },
            child: CircleAvatar(
              backgroundColor: task.isCompleted
                  ? Colors.green.shade50
                  : complexityColor.withValues(alpha: 0.1),
              child: Icon(
                task.isCompleted
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: task.isCompleted ? Colors.green : complexityColor,
                size: 22,
              ),
            ),
          ),
          title: Text(
            task.title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              decoration:
              task.isCompleted ? TextDecoration.lineThrough : null,
              color: task.isCompleted ? Colors.grey : Colors.black87,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Chips row
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _chip(_complexityLabel(task.complexity), complexityColor),
                    _chip('${task.durationMinutes} мин', Colors.indigo),
                    if (task.suggestedTimeSlot != null &&
                        task.suggestedTimeSlot!.isNotEmpty)
                      _chip(task.suggestedTimeSlot!, Colors.deepPurple),
                    GestureDetector(
                      onTap: () => _editDeadline(context, task, provider),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: (task.urgencyScore >= 0.8
                              ? Colors.red
                              : Colors.blueGrey)
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: (task.urgencyScore >= 0.8
                                  ? Colors.red
                                  : Colors.blueGrey)
                                  .withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_calendar,
                                size: 10,
                                color: task.urgencyScore >= 0.8
                                    ? Colors.red
                                    : Colors.blueGrey),
                            const SizedBox(width: 3),
                            Text(
                              'Рок: ${DateFormat('dd.MM').format(task.deadline)}',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: task.urgencyScore >= 0.8
                                      ? Colors.red
                                      : Colors.blueGrey,
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                // AI scheduling advice
                if (task.schedulingAdvice != null &&
                    task.schedulingAdvice!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.smart_toy,
                          size: 12, color: Colors.deepPurple),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          task.schedulingAdvice!,
                          style: const TextStyle(
                              fontSize: 11,
                              color: Colors.deepPurple,
                              fontStyle: FontStyle.italic),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          trailing: task.urgencyScore >= 0.9 && !task.isCompleted
              ? Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: const Text('ИТНО',
                style: TextStyle(
                    color: Colors.red,
                    fontSize: 10,
                    fontWeight: FontWeight.bold)),
          )
              : null,
        ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 10, color: color, fontWeight: FontWeight.w600)),
    );
  }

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

  String _complexityLabel(TaskComplexity c) {
    switch (c) {
      case TaskComplexity.high:
        return 'Висока 🔴';
      case TaskComplexity.medium:
        return 'Средна 🟡';
      case TaskComplexity.low:
        return 'Ниска 🟢';
    }
  }
}