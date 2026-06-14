import 'dart:convert';
import 'package:dart_openai/dart_openai.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

class AIService {
  static const String _apiKey = 'YOUR_OPENAI_API_KEY';

  static const List<String> _allSlots = [
    '08:00 – 09:00',
    '09:00 – 10:00',
    '09:00 – 10:30',
    '09:00 – 11:00',
    '10:00 – 11:00',
    '10:00 – 11:30',
    '10:30 – 12:00',
    '11:00 – 12:00',
    '11:00 – 12:30',
    '12:00 – 13:00',
    '13:00 – 14:00',
    '14:00 – 15:00',
    '14:00 – 15:30',
    '15:00 – 16:00',
    '15:00 – 16:30',
    '16:00 – 17:00',
    '16:00 – 17:30',
    '17:00 – 18:00',
    '18:00 – 19:00',
    '19:00 – 20:00',
    '20:00 – 21:00',
  ];

  // ── Macedonian day names ───────────────────────────────────────────────────
  static const List<String> _mkDays = [
    'Понеделник', 'Вторник', 'Среда', 'Четврток',
    'Петок', 'Сабота', 'Недела',
  ];

  // ── Public API ─────────────────────────────────────────────────────────────

  /// [existingTimeSlots]    — time slots already taken on **today** by other tasks.
  /// [existingScheduledDays] — day labels (derived from concrete scheduledDate)
  ///                           already assigned to pending tasks (used for
  ///                           per-day load balancing — max 4 per day).
  /// [existingSlotsByDay]   — optional per-day slot map for richer conflict info.
  static Future<Map<String, dynamic>> analyzeTask({
    required String title,
    required DateTime deadline,
    required double stress,
    required double sleep,
    required double fatigue,
    required double motivation,
    List<String> existingTimeSlots = const [],
    List<String> existingScheduledDays = const [],
    Map<String, List<String>> existingSlotsByDay = const {},
  }) async {
    OpenAI.apiKey = _apiKey;

    final stressPct     = (stress     * 100).toInt();
    final sleepPct      = (sleep      * 100).toInt();
    final fatiguePct    = (fatigue    * 100).toInt();
    final motivationPct = (motivation * 100).toInt();

    final deadlineStr    = DateFormat('dd.MM.yyyy').format(deadline);
    final daysLeft       = deadline.difference(DateTime.now()).inDays;
    final currentTimeStr = DateFormat('HH:mm').format(DateTime.now());

    // Build per-day slot summary for the prompt
    String _buildSlotSummary() {
      if (existingSlotsByDay.isEmpty && existingTimeSlots.isEmpty) {
        return 'Нема — ова е прва задача.';
      }
      final lines = <String>[];
      // Per-day breakdown if available
      if (existingSlotsByDay.isNotEmpty) {
        for (final entry in existingSlotsByDay.entries) {
          lines.add('${entry.key}: ${entry.value.join(', ')}');
        }
      } else {
        // Fallback: flat today list
        for (final s in existingTimeSlots) lines.add('Денес: $s');
      }
      return lines.map((l) => '• $l').join('\n');
    }

    final takenSlots = _buildSlotSummary();

    // Build per-day task count summary
    final dayCount = <String, int>{};
    for (final d in existingScheduledDays) dayCount[d] = (dayCount[d] ?? 0) + 1;
    final takenDays = dayCount.isEmpty
        ? 'Нема — ова е прва задача.'
        : dayCount.entries.map((e) => '• ${e.key}: ${e.value} задач${e.value == 1 ? 'а' : 'и'}').join('\n');

    final prompt = '''
Ти си когнитивен AI планер за студенти. Анализирај ја задачата и препорачај оптимален распоред.

═══════════════════════════════════════
КОГНИТИВНА СОСТОЈБА НА СТУДЕНТОТ:
  Стрес:      $stressPct%
  Сон:        $sleepPct%
  Замор:      $fatiguePct%
  Мотивација: $motivationPct%

ЗАДАЧА: "$title"
РОК:    $deadlineStr  (за $daysLeft дена)
ТЕКОВНО ВРЕМЕ: $currentTimeStr

ВЕЌ ЗАКАЖАНИ ВРЕМЕНСКИ СЛОТОВИ (по ден):
$takenSlots
(Слотови на различни денови НЕ СЕ преклопуваат — само слотови на ИСТ ден.)

ВЕЌ ЗАКАЖАНИ ДЕНОВИ (број задачи по ден):
$takenDays
(Максимум 4 задачи по ден. Ако ден е полн → следниот.)
═══════════════════════════════════════

ПРАВИЛА НА РАСПОРЕДУВАЊЕ:
1. suggestedTimeSlot МОРА да НЕ се преклопува со ниту еден веќе закажан слот.
   "09:00–10:30" и "09:00–11:00" СЕ ПРЕКЛОПУВААТ — забрането!
   Следниот слот мора да почне ОТКАКО завршува претходниот.
2. suggestedDay: распредели задачите рамномерно — НЕ ставај сè на "Денес".
   Максимум 4 задачи по ден — ако тој ден е веќе полн, мести на следниот.
   • Рок ≤ 1 ден  → "Денес"
   • Рок = 2 дена → "Денес" или "Утре" (зависи од оптовареноста, макс 4/ден)
   • Рок 3–5 дена → "Утре" или конкретен ден (пр. "Во Среда"), НЕ "Денес" ако денес има 4+ задачи
   • Рок 6–14 дена → конкретен ден оваа или следната недела (пр. "Во Петок", "Следниот Понеделник")
   • Рок > 14 дена → "Следната недела" или подоцна
3. Ако стрес > 70% или замор > 70% → намали сложеност и скрати траење.
4. Ако мотивација > 60% и сон > 60% → закажи сложени задачи наутро.
5. Ако замор > 60% → закажи полесни задачи попладне.
6. schedulingAdvice мора да биде СПЕЦИФИЧЕН за ОВА задача — спомни ја задачата по тип/наслов.
7. advice мора да биде КОНКРЕТЕН совет за пристап кон ОВА задача.
8. АКО suggestedDay е "Денес", suggestedTimeSlot МОРА да почне НАЈМАЛКУ 15 минути по $currentTimeStr — никогаш во минатото!

Врати СТРОГО JSON (без markdown, без текст надвор):
{
  "complexity": "low" | "medium" | "high",
  "duration": <цел број минути>,
  "suggestedDay": "<конкретен ден на македонски>",
  "suggestedTimeSlot": "HH:MM – HH:MM",
  "schedulingAdvice": "<1–2 реченици специфични за задачата и зошто тој ден/час>",
  "advice": "<1 конкретен совет за пристап кон оваа задача>"
}
''';

    try {
      debugPrint('[AIService] Calling gpt-4o-mini for "$title"…');

      final chatCompletion = await OpenAI.instance.chat.create(
        model: 'gpt-4o-mini',
        messages: [
          OpenAIChatCompletionChoiceMessageModel(
            content: [
              OpenAIChatCompletionChoiceMessageContentItemModel.text(prompt),
            ],
            role: OpenAIChatMessageRole.user,
          ),
        ],
        temperature: 0.5,   // slightly higher = more varied advice per task
        maxTokens: 350,
      );

      final raw =
          chatCompletion.choices.first.message.content?.first.text ?? '{}';
      debugPrint('[AIService] GPT response: $raw');

      final result = _parseJsonResponse(raw);

      // Safety: replace slot if it OVERLAPS an existing one OR is already in the past
      final slot        = result['suggestedTimeSlot'] as String? ?? '';
      final dayRaw      = result['suggestedDay']      as String? ?? '';
      final isToday     = dayRaw.toLowerCase().contains('денес');
      final needsReplace = _overlapsAny(slot, existingTimeSlots) ||
          (isToday && _isSlotInPast(slot));
      if (needsReplace) {
        result['suggestedTimeSlot'] = _nextFreeSlot(
            existingTimeSlots, stress, fatigue, sleep, motivation,
            isToday: isToday);
        result['schedulingAdvice'] =
        '${result['schedulingAdvice'] ?? ''} (Временскиот слот е автоматски приспособен.)';
      }

      return result;
    } catch (e) {
      debugPrint('[AIService] GPT call failed: $e — using rule-based fallback');
      return _fallbackAnalysis(
        title: title,
        deadline: deadline,
        daysLeft: daysLeft,
        stress: stress,
        fatigue: fatigue,
        sleep: sleep,
        motivation: motivation,
        existingTimeSlots: existingTimeSlots,
        existingScheduledDays: existingScheduledDays,
      );
    }
  }

  // ── JSON parsing ──────────────────────────────────────────────────────────
  static Map<String, dynamic> _parseJsonResponse(String raw) {
    try {
      final clean = raw
          .replaceAll('```json', '')
          .replaceAll('```', '')
          .trim();
      return jsonDecode(clean) as Map<String, dynamic>;
    } catch (_) {
      return _defaultResult();
    }
  }

  // ── Rule-based fallback ────────────────────────────────────────────────────
  static Map<String, dynamic> _fallbackAnalysis({
    required String title,
    required DateTime deadline,
    required int daysLeft,
    required double stress,
    required double fatigue,
    required double sleep,
    required double motivation,
    List<String> existingTimeSlots = const [],
    List<String> existingScheduledDays = const [],
  }) {
    final t = title.toLowerCase();

    // ── Step 1: Complexity + base duration + task-specific advice ─────────
    String complexity;
    int baseDuration;
    String taskAdvice;
    String taskCategory;

    if (_has(t, [
      'дипломски', 'дипломска', 'магистерски', 'магистерска',
      'теза', 'дисертација', 'докторски', 'докторска', 'припрема',
    ])) {
      complexity = 'high'; baseDuration = 120; taskCategory = 'дипломска работа';
      taskAdvice = 'Подели го трудот на поглавја и работи едно по едно — не гледај го целото одеднаш.';
    } else if (_has(t, [
      'апликација', 'мобилна', 'веб', 'програмирање', 'развој', 'кодирање',
      'flutter', 'android', 'ios', 'backend', 'frontend',
      'алгоритам', 'програма', 'софтвер', 'имплементација', 'архитектура',
    ])) {
      complexity = 'high'; baseDuration = 100; taskCategory = 'програмирање';
      taskAdvice = 'Прво дефинирај ги барањата и структурата — кодот ќе дојде полесно.';
    } else if (_has(t, ['проект', 'истражување', 'истражувачки', 'научен', 'студија'])) {
      complexity = 'high'; baseDuration = 90; taskCategory = 'истражување';
      taskAdvice = 'Започни со преглед на литература — тоа ќе ти даде насока за целото истражување.';
    } else if (_has(t, ['анализа', 'извештај', 'семинарска', 'елаборат'])) {
      complexity = 'high'; baseDuration = 85; taskCategory = 'анализа';
      taskAdvice = 'Собери ги сите податоци прво, па пишувај — никогаш обратно.';
    } else if (_has(t, ['испит', 'финален', 'државен', 'матурски'])) {
      complexity = 'high'; baseDuration = 90; taskCategory = 'испит';
      taskAdvice = 'Прегледај ги старите прашања и правај кратки тестови на себе — активното учење работи.';
    } else if (_has(t, ['математика', 'физика', 'хемија', 'статистика', 'калкулус', 'интеграл'])) {
      complexity = 'high'; baseDuration = 75; taskCategory = 'точни науки';
      taskAdvice = 'Реши пример задача пред да почнеш со новото — загревај го мозокот.';
    } else if (_has(t, ['колоквиум', 'тест', 'проверка', 'контролна', 'квиз'])) {
      complexity = 'medium'; baseDuration = 60; taskCategory = 'колоквиум';
      taskAdvice = 'Направи еден лист со клучни поими и формули — тоа е твојот компас за учење.';
    } else if (_has(t, ['есеј', 'состав', 'пишување', 'напиши'])) {
      complexity = 'medium'; baseDuration = 55; taskCategory = 'пишување';
      taskAdvice = 'Напиши прв груб нацрт без да се исправаш — совршенството е непријател на готовото.';
    } else if (_has(t, ['презентација', 'слајдови', 'говор', 'реферат'])) {
      complexity = 'medium'; baseDuration = 60; taskCategory = 'презентација';
      taskAdvice = 'Прво подготви наратив — приказна, па слајдови. Публиката следи приказни, не точки.';
    } else if (_has(t, ['лабораторија', 'лабораториска', 'лаб', 'вежба', 'практична'])) {
      complexity = 'medium'; baseDuration = 50; taskCategory = 'лабораторија';
      taskAdvice = 'Прочитај ги упатствата однапред — во лабораторијата нема место за изненадувања.';
    } else if (_has(t, ['биологија', 'географија', 'историја', 'филозофија', 'социологија', 'психологија'])) {
      complexity = 'medium'; baseDuration = 55; taskCategory = 'хуманистика';
      taskAdvice = 'Поврзи градивото со примери од реалниот живот — така останува во меморијата.';
    } else if (_has(t, ['јазик', 'граматика', 'вокабулар', 'превод', 'англиски', 'германски'])) {
      complexity = 'medium'; baseDuration = 45; taskCategory = 'јазик';
      taskAdvice = 'Учи нови зборови во контекст на цела реченица — изолираните зборови се заборавуваат.';
    } else if (_has(t, ['домашна', 'задача', 'задолжение'])) {
      complexity = 'medium'; baseDuration = 45; taskCategory = 'домашна задача';
      taskAdvice = 'Реши го најтешкиот дел прв, додека концентрацијата е највисока.';
    } else if (_has(t, ['учење', 'учи', 'повторување', 'подготовка', 'подготви'])) {
      complexity = 'medium'; baseDuration = 50; taskCategory = 'учење';
      taskAdvice = 'Помодоро метода: 25 мин фокус → 5 мин пауза → повтори 4 пати → подолга пауза.';
    } else if (_has(t, ['читање', 'прочитај', 'прегледај'])) {
      complexity = 'low'; baseDuration = 35; taskCategory = 'читање';
      taskAdvice = 'Читај активно — прави белешки со свои зборови, не само подвлекувај.';
    } else if (_has(t, ['белешки', 'организирање', 'уредување', 'средување'])) {
      complexity = 'low'; baseDuration = 25; taskCategory = 'организирање';
      taskAdvice = 'Организирај по теми, не по датум — содржинската логика те води побрзо.';
    } else if (_has(t, ['резиме', 'сумаризирај'])) {
      complexity = 'low'; baseDuration = 30; taskCategory = 'резиме';
      taskAdvice = 'Ограничи се на 3 главни поенти — ако не можеш да ги набројат 3, не разбираш доволно.';
    } else {
      complexity = 'medium'; taskCategory = 'задача';
      baseDuration = 40 + (title.length % 25);
      taskAdvice = 'Запиши ги сите потребни чекори пред да почнеш — ќе заштедиш половина од времето.';
    }

    // ── Step 2: Adjust complexity for high cognitive load ─────────────────
    if (stress > 0.7 || fatigue > 0.7) {
      if (complexity == 'high') complexity = 'medium';
      else if (complexity == 'medium') complexity = 'low';
    }

    // ── Step 3: Duration adjustment ───────────────────────────────────────
    int duration = baseDuration;
    if (sleep < 0.4 || motivation < 0.4) duration = (duration * 1.3).round();
    if (sleep > 0.7 && motivation > 0.7 && stress < 0.3) duration = (duration * 0.85).round();

    // ── Step 4: Smart day distribution ────────────────────────────────────
    final suggestedDay = _suggestDay(
      daysLeft: daysLeft,
      deadline: deadline,
      existingScheduledDays: existingScheduledDays,
      complexity: complexity,
    );

    // ── Step 5: Best non-overlapping time slot ────────────────────────────
    final isToday = suggestedDay.toLowerCase().contains('денес');
    final timeSlot = _nextFreeSlot(
      existingTimeSlots, stress, fatigue, sleep, motivation,
      preferHighComplexityMorning: complexity == 'high',
      isToday: isToday,
    );

    // ── Step 6: Task-specific scheduling advice ───────────────────────────
    final schedulingAdvice = _buildSchedulingAdvice(
      taskCategory: taskCategory,
      suggestedDay: suggestedDay,
      daysLeft: daysLeft,
      complexity: complexity,
      stress: stress,
      sleep: sleep,
      fatigue: fatigue,
      motivation: motivation,
      hasOtherTasks: existingTimeSlots.isNotEmpty,
    );

    return {
      'complexity': complexity,
      'duration': duration,
      'suggestedDay': suggestedDay,
      'suggestedTimeSlot': timeSlot,
      'schedulingAdvice': schedulingAdvice,
      'advice': taskAdvice,
    };
  }

  // ── Smart day suggestion ──────────────────────────────────────────────────
  /// Distributes tasks across days instead of piling them all on "Денес".
  static String _suggestDay({
    required int daysLeft,
    required DateTime deadline,
    required List<String> existingScheduledDays,
    required String complexity,
  }) {
    // Hard deadline: must be today regardless of load
    if (daysLeft <= 0) return 'Денес (итно!)';
    if (daysLeft == 1) return 'Денес';

    // Count how many tasks are already on each day
    final todayCount = existingScheduledDays
        .where((d) => d.startsWith('Денес'))
        .length;
    final tomorrowCount = existingScheduledDays
        .where((d) => d.startsWith('Утре'))
        .length;

    // Maximum tasks per day before we start distributing
    const maxPerDay = 4;

    if (daysLeft == 2) {
      return (todayCount < maxPerDay) ? 'Денес' : 'Утре';
    }

    if (daysLeft <= 5) {
      // 3–5 days: prefer tomorrow or day after if today is full
      if (todayCount < maxPerDay) return 'Денес';
      if (tomorrowCount < maxPerDay) return 'Утре';
      // Fallback to a specific named day
      return _namedDay(2, deadline);
    }

    if (daysLeft <= 10) {
      // 6–10 days: don't put on today unless today is empty
      if (todayCount == 0 && complexity != 'high') return 'Денес';
      if (tomorrowCount < maxPerDay) return 'Утре';
      // Spread to specific days in the coming week
      final offset = _findLeastLoadedOffset(existingScheduledDays, 2, 5);
      return _namedDay(offset, deadline);
    }

    if (daysLeft <= 21) {
      // 11–21 days: schedule in the next 3–7 days
      final offset = _findLeastLoadedOffset(existingScheduledDays, 3, 7);
      return _namedDay(offset, deadline);
    }

    // More than 3 weeks away → schedule next week
    return 'Следната недела';
  }

  /// Returns a Macedonian day name for today + [offset] days.
  static String _namedDay(int offset, DateTime deadline) {
    if (offset == 0) return 'Денес';
    if (offset == 1) return 'Утре';
    final target = DateTime.now().add(Duration(days: offset));
    // Don't suggest past the deadline
    if (target.isAfter(deadline)) return 'Денес';
    final name = _mkDays[target.weekday - 1]; // e.g. "Среда"
    return 'Во $name';
  }

  /// Finds the offset (1..maxOffset) with the fewest existing tasks.
  static int _findLeastLoadedOffset(
      List<String> existingDays, int minOffset, int maxOffset) {
    int bestOffset = minOffset;
    int bestCount = 999;
    for (int off = minOffset; off <= maxOffset; off++) {
      final target = DateTime.now().add(Duration(days: off));
      final name = _mkDays[target.weekday - 1];
      final count = existingDays.where((d) => d.contains(name)).length;
      if (count < bestCount) {
        bestCount = count;
        bestOffset = off;
      }
    }
    return bestOffset;
  }

  // ── Task-specific scheduling advice ──────────────────────────────────────
  /// Generates advice that references the specific task category + urgency +
  /// cognitive state.  Every category gets a DIFFERENT final sentence so even
  /// tasks analysed in the same session produce varied text.
  static String _buildSchedulingAdvice({
    required String taskCategory,
    required String suggestedDay,
    required int daysLeft,
    required String complexity,
    required double stress,
    required double sleep,
    required double fatigue,
    required double motivation,
    bool hasOtherTasks = false,
  }) {
    final dayLabel =
    suggestedDay.startsWith('Денес') ? 'денес' : suggestedDay.toLowerCase();

    // ── 1. Urgency sentence (varies by daysLeft) ─────────────────────────
    final String urgencyPart;
    if (daysLeft <= 0) {
      urgencyPart = 'Рокот за "$taskCategory" е ДЕНЕС — прво ова!';
    } else if (daysLeft == 1) {
      urgencyPart = 'Рокот за $taskCategory е утре — не одложувај.';
    } else if (daysLeft <= 3) {
      urgencyPart = 'Рокот е за $daysLeft дена — "$taskCategory" треба $dayLabel.';
    } else if (daysLeft <= 7) {
      urgencyPart =
      '"${_cap(taskCategory)}" е закажана за $dayLabel — имаш $daysLeft дена.';
    } else {
      urgencyPart =
      '"${_cap(taskCategory)}" е планирана за $dayLabel ($daysLeft дена до рок).';
    }

    // ── 2. Short cognitive-state prefix ──────────────────────────────────
    final String cognitivePrefix;
    if (fatigue > 0.7 && complexity == 'high') {
      cognitivePrefix = 'Висок замор + сложена задача →';
    } else if (stress > 0.65) {
      cognitivePrefix = 'Висок стрес →';
    } else if (sleep < 0.4) {
      cognitivePrefix = 'Малку сон →';
    } else if (motivation > 0.7 && daysLeft > 3) {
      cognitivePrefix = 'Мотивацијата е висока →';
    } else if (complexity == 'low') {
      cognitivePrefix = 'Лесна задача →';
    } else {
      cognitivePrefix = 'Совет →';
    }

    // ── 3. Category-unique tip (different for every task type) ────────────
    final String categoryTip = _getCategoryWorkTip(taskCategory);

    // ── 4. Optional rest reminder when other tasks exist ─────────────────
    final String restNote = hasOtherTasks
        ? ' 🧘 После: ${_getRelaxTip(taskCategory)}'
        : '';

    return '$urgencyPart $cognitivePrefix $categoryTip$restNote';
  }

  static String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  /// Returns a unique work tip for each task category.
  static String _getCategoryWorkTip(String category) {
    const tips = <String, String>{
      'дипломска работа':
      'подели го трудот по поглавја и работи едно денес — не целото одеднаш.',
      'програмирање':
      'прво разбери го проблемот на хартија, па отвори го едиторот.',
      'истражување':
      'почни со 3 клучни извори — тие ќе го дефинираат правецот.',
      'анализа':
      'собери ги сите факти пред да заклучуваш — редоследот е важен.',
      'испит':
      'активното тестирање на себе вреди повеќе отколку пасивно читање.',
      'колоквиум':
      'направи листа од 10 клучни поими и научи ги темелно.',
      'точни науки':
      'реши 2–3 слични примери за загревање пред главниот проблем.',
      'пишување':
      'прв нацрт без исправање — совршенството е непријател на завршеното.',
      'презентација':
      'приказна прво, па слајдови — публиката следи нарации, не точки.',
      'лабораторија':
      'прочитај го упатството однапред — изненадувањата во лаб чинат.',
      'хуманистика':
      'поврзи со конкретен пример од реалниот свет — апстрактното се памти подобро.',
      'јазик':
      'учи нови зборови во цели реченици — изолираните зборови се заборавуваат.',
      'домашна задача':
      'почни со најтешкиот дел — концентрацијата е највисока на почетокот.',
      'учење':
      'помодоро: 25 мин фокус → 5 мин пауза → по 4 сесии направи подолга пауза.',
      'читање':
      'прави белешки со свои зборови — читањето без белешки е читање без памтење.',
      'организирање':
      'организирај по теми, не по датум — содржинската логика го забрзува пронаоѓањето.',
      'резиме':
      'ограничи се на 3 главни поенти — ако не можеш, не разбираш доволно.',
      'задача':
      'запиши ги сите чекори пред да почнеш — заштедуваш половина од времето.',
    };
    return tips[category] ?? 'фокусирај се на еден чекор во исто време.';
  }

  /// Returns a short, category-tailored relaxation suggestion.
  static String _getRelaxTip(String category) {
    const relax = <String, String>{
      'дипломска работа': 'прошетај 10 мин — мозокот обработува во позадина.',
      'програмирање':    'стани и истегни се — кодот ти ќе изгледа поинаку по пауза.',
      'истражување':     'напиј вода и погледни низ прозорец 5 мин.',
      'анализа':         'прошетај или напиши 3 работи за кои си благодарен.',
      'испит':           'кратки скокови или длабоко дишење — кислородот помага.',
      'колоквиум':       'слушај тивка музика или медитирај 5 мин.',
      'точни науки':     'правете 10 скокови или напиј голем чај.',
      'пишување':        'прочитај нешто за уживање 10 мин — мозокот се ресетира.',
      'презентација':    'вежбај со гласен говор 5 мин — и за одмор и за подготовка.',
      'лабораторија':    'прошетај и изброј 5 работи кои ги гледаш — заземјување.',
      'хуманистика':     'разговарај со некого 5 мин — социјалниот мозок се одмора.',
      'јазик':           'слушај песна на тој јазик — уживање е и учење.',
      'домашна задача':  'направи 5 мин растегнување или скокање.',
      'учење':           'нацртај умствена мапа на она што го научи — консолидира.',
      'читање':          'затвори очи 2 мин и сумирај ментално — помага за памтење.',
      'организирање':    'направи кафе/чај и гледај 5 мин во ниедна конкретна точка.',
      'резиме':          'прошетај и кажи наглас клучните поенти — говорот зацврстува.',
      'задача':          'правете 5 мин дишење: 4 сек вдиши, 4 задржи, 4 издиши.',
    };
    return relax[category] ?? 'одмори 10 мин пред следната задача.';
  }

  // ── Pick next free non-overlapping slot ───────────────────────────────────
  static String _nextFreeSlot(
      List<String> taken,
      double stress,
      double fatigue,
      double sleep,
      double motivation, {
        bool preferHighComplexityMorning = false,
        bool isToday = false,
      }) {
    // When scheduling for today, only consider slots that start ≥ now + 15 min
    final int nowPlus15 = isToday
        ? DateTime.now().hour * 60 + DateTime.now().minute + 15
        : 0;

    bool isFuture(String s) {
      if (!isToday) return true;
      final mins = _toMinutes(s);
      return mins != null && mins[0] >= nowPlus15;
    }

    List<String> preferred;

    if (fatigue > 0.65) {
      preferred = [
        '14:00 – 15:00', '15:00 – 16:00', '16:00 – 17:00',
        '14:00 – 15:30', '15:00 – 16:30', '13:00 – 14:00',
      ];
    } else if (preferHighComplexityMorning || (motivation > 0.6 && sleep > 0.55)) {
      preferred = [
        '09:00 – 10:30', '09:00 – 11:00', '10:00 – 11:30',
        '08:00 – 09:00', '10:30 – 12:00', '11:00 – 12:30',
      ];
    } else if (stress > 0.65) {
      preferred = [
        '10:00 – 11:00', '11:00 – 12:00', '09:00 – 10:00',
        '10:30 – 12:00', '12:00 – 13:00',
      ];
    } else {
      preferred = [
        '09:00 – 10:00', '10:00 – 11:00', '11:00 – 12:00',
        '09:00 – 10:30', '10:00 – 11:30',
      ];
    }

    for (final slot in [...preferred, ..._allSlots]) {
      if (isFuture(slot) && !_overlapsAny(slot, taken, bufferMinutes: 15)) {
        return slot;
      }
    }
    // Last resort: evening slot (always in the future for any reasonable use)
    return '20:00 – 21:00';
  }

  // ── Time helpers ─────────────────────────────────────────────────────────

  /// Returns true if the slot's start time is already in the past
  /// (i.e. less than 15 minutes from now).
  static bool _isSlotInPast(String slot) {
    final mins = _toMinutes(slot);
    if (mins == null) return false;
    final nowPlus15 = DateTime.now().hour * 60 + DateTime.now().minute + 15;
    return mins[0] < nowPlus15;
  }

  // ── Time-overlap helpers ──────────────────────────────────────────────────
  /// [bufferMinutes] adds a rest gap after each existing slot.
  /// Pass 15 when picking a NEW slot (enforces a break between tasks).
  /// Pass 0 for the post-GPT safety check so we only reject true overlaps.
  static bool _overlapsAny(String slot, List<String> existing,
      {int bufferMinutes = 0}) {
    final proposed = _toMinutes(slot);
    if (proposed == null) return false;
    for (final ex in existing) {
      final e = _toMinutes(ex);
      if (e == null) continue;
      // proposed overlaps [e.start … e.end + buffer]
      if (proposed[0] < e[1] + bufferMinutes && proposed[1] > e[0]) return true;
    }
    return false;
  }

  static List<int>? _toMinutes(String slot) {
    try {
      final parts = slot.split(RegExp(r'[–\-]'));
      final s = parts[0].trim().split(':');
      final e = parts[1].trim().split(':');
      return [
        int.parse(s[0]) * 60 + int.parse(s[1]),
        int.parse(e[0]) * 60 + int.parse(e[1]),
      ];
    } catch (_) {
      return null;
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  static bool _has(String text, List<String> keywords) =>
      keywords.any((k) => text.contains(k));

  static Map<String, dynamic> _defaultResult() => {
    'complexity': 'medium',
    'duration': 45,
    'suggestedDay': 'Денес',
    'suggestedTimeSlot': '10:00 – 11:00',
    'schedulingAdvice': 'Работи наутро додека умот е свеж.',
    'advice': 'Подели ја задачата на помали чекори.',
  };
}