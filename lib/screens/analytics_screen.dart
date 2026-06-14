import 'dart:math';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/task_provider.dart';
import '../models/task_model.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  /// 0 = this week, -1 = last week, -2 = 2 weeks ago, -3 = 3 weeks ago
  int _weekOffset = 0;

  static const int _minOffset = -3; // can go back 4 weeks total

  // ── Build daily data for the selected week ────────────────────────────────
  // index 0 = first day of window, index 6 = last day of window.
  List<_DayData> _buildWeekData(List<AcademicTask> completed) {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Last day of the selected window
    final windowEnd   = today.add(Duration(days: _weekOffset * 7));
    final windowStart = windowEnd.subtract(const Duration(days: 6));

    final mins       = List<int>.filled(7, 0);
    final taskCounts = List<int>.filled(7, 0);

    for (final task in completed) {
      if (task.completedAt == null) continue;
      final d       = task.completedAt!;
      final taskDay = DateTime(d.year, d.month, d.day);
      final diff    = taskDay.difference(windowStart).inDays;
      if (diff >= 0 && diff < 7) {
        mins[diff]       += task.actualMinutes ?? task.durationMinutes;
        taskCounts[diff] += 1;
      }
    }

    return List.generate(7, (i) {
      final date    = windowStart.add(Duration(days: i));
      const mkShort = ['Пон', 'Вто', 'Сре', 'Чет', 'Пет', 'Саб', 'Нед'];
      return _DayData(
        label:     mkShort[date.weekday - 1],
        date:      date,
        minutes:   mins[i],
        taskCount: taskCounts[i],
        isToday:   date == today,
      );
    });
  }

  String _weekLabel(List<_DayData> data) {
    final fmt = DateFormat('dd.MM');
    return '${fmt.format(data.first.date)} – ${fmt.format(data.last.date)}';
  }

  String _weekTitle() {
    if (_weekOffset == 0) return 'Оваа недела';
    if (_weekOffset == -1) return 'Минатата недела';
    return '${_weekOffset.abs()} недели назад';
  }

  @override
  Widget build(BuildContext context) {
    final provider  = Provider.of<TaskProvider>(context);
    final completed = provider.completedTasks;
    final weekData  = _buildWeekData(completed);

    final totalMins  = weekData.fold(0, (s, d) => s + d.minutes);
    final totalHours = totalMins ~/ 60;
    final totalRem   = totalMins % 60;
    final activeDays = weekData.where((d) => d.minutes > 0).length;
    final avgMins    = activeDays > 0 ? totalMins ~/ activeDays : 0;
    final maxMins    = weekData.map((d) => d.minutes).fold(0, max);
    final bestDay    = maxMins > 0
        ? weekData.firstWhere((d) => d.minutes == maxMins)
        : null;
    final chartMax   = max(60, ((maxMins / 30).ceil() * 30)).toDouble();

    return Scaffold(
      backgroundColor: const Color(0xFFF6F4FB),
      appBar: AppBar(
        title: const Text('Твојата Продуктивност'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            // ── Week navigation ───────────────────────────────────────────
            _buildWeekNav(weekData),
            const SizedBox(height: 20),

            // ── Summary stats ─────────────────────────────────────────────
            _buildStatsRow(
              totalHours: totalHours,
              totalRem: totalRem,
              avgMins: avgMins,
              activeDays: activeDays,
              bestDay: bestDay,
            ),
            const SizedBox(height: 24),

            // ── Bar chart ─────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(12, 20, 16, 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.deepPurple.withValues(alpha: 0.07),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bar_chart,
                          color: Colors.deepPurple, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Минути учење — ${_weekLabel(weekData)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.deepPurple),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  completed.isEmpty || totalMins == 0
                      ? _buildNoDataState()
                      : SizedBox(
                    height: 220,
                    child: BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        maxY: chartMax,
                        minY: 0,
                        barTouchData: BarTouchData(
                          touchTooltipData: BarTouchTooltipData(
                            tooltipBgColor: Colors.deepPurple.shade700,
                            getTooltipItem: (group, _, rod, __) {
                              final d   = weekData[group.x];
                              final hrs = d.minutes ~/ 60;
                              final rem = d.minutes % 60;
                              final timeStr = hrs > 0
                                  ? '${hrs}ч ${rem}м'
                                  : '${rem}м';
                              return BarTooltipItem(
                                '${d.label}\n$timeStr\n${d.taskCount} задачи',
                                const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600),
                              );
                            },
                          ),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 36,
                              getTitlesWidget: (value, _) {
                                final d = weekData[value.toInt()];
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Column(
                                    children: [
                                      Text(
                                        d.label,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: d.isToday
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: d.isToday
                                              ? Colors.deepPurple
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                      if (d.isToday)
                                        Container(
                                          margin: const EdgeInsets.only(top: 2),
                                          width: 4,
                                          height: 4,
                                          decoration: const BoxDecoration(
                                            color: Colors.deepPurple,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 42,
                              interval: chartMax / 4,
                              getTitlesWidget: (value, _) {
                                if (value == 0) {
                                  return const Text('0',
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey));
                                }
                                final h = value ~/ 60;
                                final m = (value % 60).toInt();
                                final label = h > 0
                                    ? (m > 0 ? '${h}ч${m}м' : '${h}ч')
                                    : '${m}м';
                                return Text(label,
                                    style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey));
                              },
                            ),
                          ),
                        ),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: chartMax / 4,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: Colors.grey.withValues(alpha: 0.15),
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        barGroups: List.generate(7, (i) {
                          final d = weekData[i];
                          return BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: d.minutes.toDouble(),
                                width: 26,
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(8)),
                                gradient: LinearGradient(
                                  colors: d.minutes == 0
                                      ? [Colors.grey.shade200, Colors.grey.shade200]
                                      : d.isToday
                                      ? [Colors.deepPurple, Colors.indigo]
                                      : [
                                    Colors.deepPurple.withValues(alpha: 0.55),
                                    Colors.indigo.withValues(alpha: 0.55),
                                  ],
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Daily breakdown ───────────────────────────────────────────
            if (completed.isNotEmpty && totalMins > 0) ...[
              const SizedBox(height: 24),
              _buildDailyBreakdown(weekData),
            ],

            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  // ── Week navigation bar ───────────────────────────────────────────────────
  Widget _buildWeekNav(List<_DayData> weekData) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.deepPurple.withValues(alpha: 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // ← go further back
          IconButton(
            icon: Icon(
              Icons.chevron_left,
              color: _weekOffset > _minOffset
                  ? Colors.deepPurple
                  : Colors.grey.shade300,
            ),
            onPressed: _weekOffset > _minOffset
                ? () => setState(() => _weekOffset--)
                : null,
          ),

          // Week label
          Expanded(
            child: Column(
              children: [
                Text(
                  _weekTitle(),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.deepPurple,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 2),
                Text(
                  _weekLabel(weekData),
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),

          // → go to more recent week
          IconButton(
            icon: Icon(
              Icons.chevron_right,
              color: _weekOffset < 0
                  ? Colors.deepPurple
                  : Colors.grey.shade300,
            ),
            onPressed: _weekOffset < 0
                ? () => setState(() => _weekOffset++)
                : null,
          ),
        ],
      ),
    );
  }

  // ── Stats row ─────────────────────────────────────────────────────────────
  Widget _buildStatsRow({
    required int totalHours,
    required int totalRem,
    required int avgMins,
    required int activeDays,
    required _DayData? bestDay,
  }) {
    final totalLabel =
    totalHours > 0 ? '${totalHours}ч ${totalRem}м' : '${totalRem}м';
    final avgLabel   = avgMins >= 60
        ? '${avgMins ~/ 60}ч ${avgMins % 60}м'
        : '${avgMins}м';

    return Row(
      children: [
        Expanded(
            child: _statCard(
                Icons.timer_outlined, totalLabel, _weekTitle(),
                Colors.deepPurple)),
        const SizedBox(width: 12),
        Expanded(
            child: _statCard(
                Icons.today, '$activeDays дена', 'Активни денови',
                Colors.indigo)),
        const SizedBox(width: 12),
        Expanded(
            child: _statCard(
                Icons.trending_up,
                activeDays > 0 ? avgLabel : '—',
                'Просек/ден',
                Colors.teal)),
      ],
    );
  }

  Widget _statCard(IconData icon, String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  // ── Daily breakdown list ──────────────────────────────────────────────────
  Widget _buildDailyBreakdown(List<_DayData> weekData) {
    final active = weekData.where((d) => d.minutes > 0).toList().reversed.toList();
    if (active.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.deepPurple.withValues(alpha: 0.07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.list_alt, color: Colors.deepPurple, size: 18),
              const SizedBox(width: 8),
              const Text(
                'Дневен преглед',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.deepPurple),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...active.map((d) => _dayRow(d)),
        ],
      ),
    );
  }

  Widget _dayRow(_DayData d) {
    final hrs    = d.minutes ~/ 60;
    final rem    = d.minutes % 60;
    final label  = hrs > 0 ? '${hrs}ч ${rem}м' : '${rem}м';
    const fullDay = [
      'Понеделник', 'Вторник', 'Среда', 'Четврток',
      'Петок', 'Сабота', 'Недела'
    ];
    final dayName = d.isToday ? 'Денес' : fullDay[d.date.weekday - 1];
    final dateStr = DateFormat('dd.MM').format(d.date);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: d.isToday
                  ? Colors.deepPurple.shade50
                  : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                d.label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: d.isToday
                        ? Colors.deepPurple
                        : Colors.grey.shade600),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(dayName,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: d.isToday
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: d.isToday
                                    ? Colors.deepPurple
                                    : Colors.black87)),
                        Text(dateStr,
                            style: TextStyle(
                                fontSize: 10,
                                color: Colors.grey.shade400)),
                      ],
                    ),
                    Text(label,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: d.isToday
                                ? Colors.deepPurple
                                : Colors.black54)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: d.minutes / max(1, 240),
                          backgroundColor: Colors.grey.shade100,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            d.isToday
                                ? Colors.deepPurple
                                : Colors.deepPurple.withValues(alpha: 0.45),
                          ),
                          minHeight: 6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${d.taskCount} задачи',
                      style: TextStyle(
                          fontSize: 10, color: Colors.grey.shade400),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────────
  Widget _buildNoDataState() {
    return SizedBox(
      height: 140,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bar_chart, size: 48, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              'Нема завршени задачи во овој период.',
              style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────
class _DayData {
  final String   label;
  final DateTime date;
  final int      minutes;
  final int      taskCount;
  final bool     isToday;
  const _DayData({
    required this.label,
    required this.date,
    required this.minutes,
    required this.taskCount,
    required this.isToday,
  });
}