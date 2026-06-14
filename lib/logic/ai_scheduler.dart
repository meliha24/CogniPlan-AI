import '../models/task_model.dart';

class AIScheduler {
  // Главна функција која го генерира планот за ДЕНЕС
  static List<AcademicTask> getDailyPlan(List<AcademicTask> allTasks, double currentEnergy) {
    // 1. Филтрирај само недовршени задачи
    List<AcademicTask> pending = allTasks.where((t) => !t.isCompleted).toList();

    // 2. AI Сортирање (Scoring Algorithm)
    pending.sort((a, b) {
      double scoreA = _calculatePriorityScore(a, currentEnergy);
      double scoreB = _calculatePriorityScore(b, currentEnergy);
      return scoreB.compareTo(scoreA); // Највисокиот скор оди прв
    });

    return pending;
  }

  static double _calculatePriorityScore(AcademicTask task, double energy) {
    // Формула: (Итност * 0.6) + (Когнитивно совпаѓање * 0.4)

    // Користиме urgencyScore од моделот
    double urgencyPart = task.urgencyScore * 0.6;

    // Когнитивно совпаѓање: Базирано на когнитивната тежина на задачата
    // Пресметуваме колку тежината на задачата е блиску до моменталната енергија
    double cognitiveMatch = 1.0 - (task.cognitiveWeight - energy).abs();
    double cognitivePart = cognitiveMatch * 0.4;

    return urgencyPart + cognitivePart;
  }
}