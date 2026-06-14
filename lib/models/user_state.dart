class UserState {
  final double stress;      // 0.0 (низок) - 1.0 (висок)
  final double sleep;       // 0.0 (лош) - 1.0 (одличен)
  final double fatigue;     // 0.0 (одморен) - 1.0 (многу изморен)
  final double motivation;  // 0.0 (никаква) - 1.0 (висока)
  final DateTime timestamp;

  UserState({
    required this.stress,
    required this.sleep,
    required this.fatigue,
    required this.motivation,
    required this.timestamp,
  });

  // Напредна формула за Когнитивен Капацитет (Cognitive Readiness Index)
  double calculateCognitiveScore() {
    // 1. Позитивни фактори (База на енергија)
    // Сонот е најважен (40%), мотивацијата е „гориво“ (30%)
    double positiveBase = (sleep * 0.40) + (motivation * 0.30);

    // 2. Негативни фактори (Когнитивен товар)
    // Заморот и стресот го намалуваат капацитетот
    // Користиме тежина од 0.15 за секој за да остане балансирано
    double negativeDrag = (stress * 0.15) + (fatigue * 0.15);

    // 3. Финална пресметка
    // Почнуваме од неутрална точка (0.3) за да не биде никогаш 0
    double score = 0.3 + positiveBase - negativeDrag;

    // Осигуруваме вредност помеѓу 10% и 100%
    return score.clamp(0.1, 1.0);
  }
}