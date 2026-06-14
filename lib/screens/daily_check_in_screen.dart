import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/task_provider.dart';

class DailyCheckInScreen extends StatefulWidget {
  const DailyCheckInScreen({super.key});

  @override
  State<DailyCheckInScreen> createState() => _DailyCheckInScreenState();
}

class _DailyCheckInScreenState extends State<DailyCheckInScreen> {
  double _stress = 0.5;
  double _sleep = 0.5;
  double _fatigue = 0.5;
  double _motivation = 0.5;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadLastSavedState();
  }

  Future<void> _loadLastSavedState() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isLoading = true);

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('daily_metrics')
          .orderBy('timestamp', descending: true)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final data = snapshot.docs.first.data();
        setState(() {
          _stress = (data['stress'] as num?)?.toDouble() ?? 0.5;
          _sleep = (data['sleep'] as num?)?.toDouble() ?? 0.5;
          _fatigue = (data['fatigue'] as num?)?.toDouble() ?? 0.5;
          _motivation = (data['motivation'] as num?)?.toDouble() ?? 0.5;
        });
      }
    } catch (e) {
      debugPrint("Грешка при вчитување: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitDailyMetrics() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isLoading = true);

    try {
      // Derived capacity used only for persistence / analytics
      double capacity =
          (_sleep * 0.4 + _motivation * 0.3) - (_stress * 0.15 + _fatigue * 0.15);
      capacity = capacity.clamp(0.1, 1.0);

      final String dateId = DateTime.now().toIso8601String().substring(0, 10);

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('daily_metrics')
          .doc(dateId)
          .set({
        'stress': _stress,
        'sleep': _sleep,
        'fatigue': _fatigue,
        'motivation': _motivation,
        'calculatedCapacity': capacity,
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        // Push ALL 4 individual factors to the provider
        Provider.of<TaskProvider>(context, listen: false).setCognitiveFactors(
          stress: _stress,
          sleep: _sleep,
          fatigue: _fatigue,
          motivation: _motivation,
        );

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Состојбата е зачувана. AI планот е ажуриран!")),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Грешка: $e")));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Live capacity preview
    double capacity =
        (_sleep * 0.4 + _motivation * 0.3) - (_stress * 0.15 + _fatigue * 0.15);
    capacity = capacity.clamp(0.1, 1.0);
    final int capacityPct = (capacity * 100).toInt();

    Color capacityColor;
    String capacityLabel;
    if (capacityPct >= 65) {
      capacityColor = Colors.green;
      capacityLabel = "Висок капацитет 🚀";
    } else if (capacityPct >= 40) {
      capacityColor = Colors.orange;
      capacityLabel = "Среден капацитет ⚖️";
    } else {
      capacityColor = Colors.red;
      capacityLabel = "Низок капацитет 😴";
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Дневна Состојба"),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Како се чувствуваш денес?",
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              "AI ги користи сите 4 фактори за да одреди кога и колку тешки задачи да ти препорача.",
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 24),

            _buildSliderSection(
                "Ниво на стрес", _stress,
                    (v) => setState(() => _stress = v),
                Icons.psychology, Colors.red),
            _buildSliderSection(
                "Квалитет на сон", _sleep,
                    (v) => setState(() => _sleep = v),
                Icons.bedtime, Colors.blue),
            _buildSliderSection(
                "Чувство на замор", _fatigue,
                    (v) => setState(() => _fatigue = v),
                Icons.battery_alert, Colors.orange),
            _buildSliderSection(
                "Мотивација", _motivation,
                    (v) => setState(() => _motivation = v),
                Icons.auto_awesome, Colors.green),

            const SizedBox(height: 12),

            // Live cognitive capacity card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: capacityColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: capacityColor.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: capacityColor.withValues(alpha: 0.15),
                    child: Icon(Icons.psychology_alt,
                        color: capacityColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Когнитивен капацитет: $capacityPct%",
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: capacityColor),
                        ),
                        Text(
                          capacityLabel,
                          style: TextStyle(
                              fontSize: 12,
                              color: capacityColor.withValues(alpha: 0.8)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  elevation: 5,
                ),
                onPressed: _submitDailyMetrics,
                child: const Text("ЗАЧУВАЈ И ОПТИМИЗИРАЈ",
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSliderSection(String label, double value,
      Function(double) onChanged, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20.0),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(width: 12),
              Text(label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w500)),
              const Spacer(),
              Text("${(value * 100).toInt()}%",
                  style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            ],
          ),
          Slider(
            value: value,
            onChanged: onChanged,
            activeColor: color,
            inactiveColor: color.withValues(alpha: 0.2),
          ),
        ],
      ),
    );
  }
}