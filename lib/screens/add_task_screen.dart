import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../services/ai_service.dart';
import '../providers/task_provider.dart';
import '../models/task_model.dart';

class AddTaskScreen extends StatefulWidget {
  const AddTaskScreen({super.key});

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  final _titleController = TextEditingController();
  DateTime _selectedDeadline = DateTime.now().add(const Duration(days: 1));

  // AI result fields
  TaskComplexity _aiComplexity = TaskComplexity.medium;
  int _aiDuration = 0;
  String _aiSuggestedDay = '';
  String _aiSuggestedTimeSlot = '';
  String _aiSchedulingAdvice = '';
  String _aiAdvice = '';
  bool _isAnalyzing = false;

  Future<void> _analyzeWithAI() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Внеси наслов на задачата прво.")),
      );
      return;
    }

    setState(() => _isAnalyzing = true);

    final provider = Provider.of<TaskProvider>(context, listen: false);

    final now       = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);

    // Derive a Macedonian day label from a concrete scheduledDate.
    const _mk = ['Понеделник', 'Вторник', 'Среда', 'Четврток', 'Петок', 'Сабота', 'Недела'];
    String dayLabel(DateTime sd) {
      final d = DateTime(sd.year, sd.month, sd.day);
      if (d == todayDate) return 'Денес';
      if (d == todayDate.add(const Duration(days: 1))) return 'Утре';
      return 'Во ${_mk[sd.weekday - 1]}';
    }

    // Existing scheduled days — derived from concrete scheduledDate so the AI
    // gets accurate per-day load instead of stale suggestedDay strings.
    final existingDays = provider.pendingTasks
        .where((t) => t.scheduledDate != null)
        .map((t) => dayLabel(t.scheduledDate!))
        .toList();

    // Time slots: group by their concrete date so we only pass same-day slots
    // to the conflict check. Slots on other days don't conflict with a new task.
    // Build a map: dateKey → list of slots.
    final Map<String, List<String>> slotsByDay = {};
    for (final t in provider.pendingTasks) {
      if (t.suggestedTimeSlot == null || t.suggestedTimeSlot!.isEmpty) continue;
      final label = t.scheduledDate != null
          ? dayLabel(t.scheduledDate!)
          : (t.suggestedDay ?? 'Денес');
      slotsByDay.putIfAbsent(label, () => []).add(t.suggestedTimeSlot!);
    }
    // For the AI call pass today's slots; future-day slots are independent.
    // The AI prompt already shows takenDays per-label so it can infer load.
    final existingSlots = slotsByDay['Денес'] ?? [];

    final result = await AIService.analyzeTask(
      title: title,
      deadline: _selectedDeadline,
      stress: provider.stress,
      sleep: provider.sleep,
      fatigue: provider.fatigue,
      motivation: provider.motivation,
      existingTimeSlots: existingSlots,
      existingScheduledDays: existingDays,
      existingSlotsByDay: slotsByDay,
    );

    setState(() {
      _aiComplexity        = _mapComplexity(result['complexity'] as String? ?? 'medium');
      _aiDuration          = (result['duration'] as num?)?.toInt() ?? 45;
      _aiSuggestedDay      = result['suggestedDay']      as String? ?? '';
      _aiSuggestedTimeSlot = result['suggestedTimeSlot'] as String? ?? '';
      _aiSchedulingAdvice  = result['schedulingAdvice']  as String? ?? '';
      _aiAdvice            = result['advice']            as String? ?? '';
      _isAnalyzing         = false;
    });
  }

  TaskComplexity _mapComplexity(String value) {
    switch (value.toLowerCase()) {
      case 'high':
        return TaskComplexity.high;
      case 'low':
        return TaskComplexity.low;
      default:
        return TaskComplexity.medium;
    }
  }

  Future<void> _saveTask() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Внеси наслов на задачата.")),
      );
      return;
    }
    if (_aiDuration == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Прво анализирај ја задачата со AI копчето.")),
      );
      return;
    }

    setState(() => _isAnalyzing = true);

    // Resolve AI day string → concrete calendar date
    final scheduledDate = _aiSuggestedDay.isNotEmpty
        ? AcademicTask.resolveDayToDate(_aiSuggestedDay)
        : null;

    final task = AcademicTask(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      complexity: _aiComplexity,
      deadline: _selectedDeadline,
      durationMinutes: _aiDuration,
      suggestedDay: _aiSuggestedDay,
      suggestedTimeSlot: _aiSuggestedTimeSlot,
      schedulingAdvice: _aiSchedulingAdvice,
      aiAdvice: _aiAdvice,
      scheduledDate: scheduledDate,
    );

    await Provider.of<TaskProvider>(context, listen: false).addTask(task);

    if (mounted) {
      setState(() => _isAnalyzing = false);
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TaskProvider>(context);
    final int capacityPct = (provider.userEnergy * 100).toInt();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Нова AI Задача"),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cognitive state summary chip row
            _buildCognitiveChips(provider),
            const SizedBox(height: 16),

            // Title field
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: "Опиши задачата",
                hintText: "пр. Напиши есеј за историја",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.edit_note),
              ),
            ),
            const SizedBox(height: 12),

            // Deadline picker
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _selectedDeadline,
                  firstDate: DateTime.now(),
                  lastDate: DateTime(2030),
                );
                if (picked != null) {
                  setState(() => _selectedDeadline = picked);
                  if (_aiDuration > 0) setState(() => _aiDuration = 0);
                }
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today, color: Colors.deepPurple),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Краен рок",
                            style: TextStyle(fontSize: 12, color: Colors.grey)),
                        Text(
                          DateFormat('dd.MM.yyyy').format(_selectedDeadline),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                    const Spacer(),
                    const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Analyze button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                icon: _isAnalyzing
                    ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  _isAnalyzing
                      ? "AI размислува..."
                      : "Анализирај со AI  •  ${capacityPct}% капацитет",
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: _isAnalyzing ? null : _analyzeWithAI,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),

            // AI result panel
            if (_aiDuration > 0) ...[
              const SizedBox(height: 20),
              _buildAIResultPanel(),
            ],

            const SizedBox(height: 28),

            // Save button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                  _aiDuration > 0 ? Colors.green.shade700 : Colors.grey,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: _aiDuration > 0 ? 4 : 0,
                ),
                onPressed: _saveTask,
                child: const Text("ДОДАЈ ВО ПЛАНОТ",
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCognitiveChips(TaskProvider provider) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _chip(Icons.psychology,
            "Стрес ${(provider.stress * 100).toInt()}%", Colors.red),
        _chip(Icons.bedtime,
            "Сон ${(provider.sleep * 100).toInt()}%", Colors.blue),
        _chip(Icons.battery_alert,
            "Замор ${(provider.fatigue * 100).toInt()}%", Colors.orange),
        _chip(Icons.auto_awesome,
            "Мотив. ${(provider.motivation * 100).toInt()}%", Colors.green),
      ],
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildAIResultPanel() {
    final complexityColor = _aiComplexity == TaskComplexity.high
        ? Colors.red
        : _aiComplexity == TaskComplexity.medium
        ? Colors.orange
        : Colors.green;
    final complexityLabel = _aiComplexity == TaskComplexity.high
        ? "Висока 🔴"
        : _aiComplexity == TaskComplexity.medium
        ? "Средна 🟡"
        : "Ниска 🟢";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.deepPurple.shade50, Colors.indigo.shade50],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.deepPurple.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              const Icon(Icons.smart_toy, color: Colors.deepPurple, size: 20),
              const SizedBox(width: 8),
              const Text("AI ПЕРСОНАЛНА ПРОЦЕНКА",
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.deepPurple,
                      fontSize: 13,
                      letterSpacing: 0.5)),
            ],
          ),
          const Divider(height: 20),

          // Complexity + Duration row
          Row(
            children: [
              Expanded(
                child: _resultTile(
                  icon: Icons.bar_chart,
                  label: "Сложеност",
                  value: complexityLabel,
                  color: complexityColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _resultTile(
                  icon: Icons.timer,
                  label: "Времетраење",
                  value: "$_aiDuration мин",
                  color: Colors.deepPurple,
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // When to do it
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.deepPurple.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.schedule,
                        size: 16, color: Colors.deepPurple),
                    const SizedBox(width: 6),
                    const Text("КОГА ДА ЈА РАБОТИШ",
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.deepPurple,
                            letterSpacing: 0.5)),
                  ],
                ),
                const SizedBox(height: 8),
                if (_aiSuggestedTimeSlot.isNotEmpty)
                  _scheduleRow(Icons.access_time, "Временски прозор:",
                      _aiSuggestedTimeSlot),
                if (_aiSchedulingAdvice.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    _aiSchedulingAdvice,
                    style: const TextStyle(
                        fontSize: 13, color: Colors.black87, height: 1.4),
                  ),
                ],
              ],
            ),
          ),

          // General advice
          if (_aiAdvice.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lightbulb_outline,
                    size: 16, color: Colors.amber),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _aiAdvice,
                    style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                        fontStyle: FontStyle.italic),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _resultTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(label,
                  style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color)),
        ],
      ),
    );
  }

  Widget _scheduleRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon,
              size: 14,
              color: Colors.deepPurple.withValues(alpha: 0.6)),
          const SizedBox(width: 6),
          Text("$label ",
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.deepPurple),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}