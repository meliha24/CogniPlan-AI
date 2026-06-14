import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/task_model.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
  FlutterLocalNotificationsPlugin();

  // ── Channel IDs ───────────────────────────────────────────────────────────
  static const String _taskChannel        = 'task_channel';
  static const String _todayChannel       = 'today_channel';
  static const String _dailyReportChannel = 'daily_report_channel';
  static const String _preTaskChannel     = 'pre_task_channel';

  // ── Motivational quotes (one per task, chosen by task-id hash) ───────────
  static const List<String> _quotes = [
    'Секое големо патување започнува со еден чекор. Тој чекор е сега. 💪',
    'Не чекај на инспирација — дела создаваат инспирација. 🔥',
    'Денешниот напор е утрешниот успех. 🚀',
    'Фокусот е суперсила. Ја имаш. ⚡',
    'Секоја задача завршена е победа над одложувањето. 🏆',
    'Мозокот е мускул — дај му работа и ќе расте. 🧠',
    'Мали чекори секој ден = огромен напредок за еден месец. 📈',
    'Не мора да се чувствуваш подготвен — само започни. 🎯',
    'Дисциплината денес е слободата утре. 🌟',
    'Верувај во процесот. Резултатите доаѓаат. ✨',
    'Тешките задачи те прават посилен — прифати го предизвикот. 💎',
    '25 минути фокус може да смени сè. Дај ги. ⏱️',
    'Грешките се дел од учењето. Погрешувај напред. 📚',
    'Твојот иден јас ти благодари за тоа што работиш сега. 🙌',
    'Не перфектно — само напред. Чекор по чекор. 👣',
    'Почни таму каде си, со она што го имаш. Тоа е доволно. 💡',
    'Секунда концентрација вреди повеќе од час расејаност. 🎓',
    'Академскиот успех е навика, не талент. Гради ја. 🏗️',
    'Тешко сега = лесно подоцна. Избери тешко. ⚔️',
    'Секоја сесија на учење те приближува до целта. Оди! 🎯',
  ];

  // ── Init & permissions ────────────────────────────────────────────────────
  static Future<void> init() async {
    tz.initializeTimeZones();

    const AndroidInitializationSettings androidSettings =
    AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings settings =
    InitializationSettings(android: androidSettings);

    await _notifications.initialize(settings);
  }

  static Future<void> requestPermissions() async {
    final androidImpl = _notifications
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.requestNotificationsPermission();
      // On Android 12 (API 31-32) SCHEDULE_EXACT_ALARM needs user approval.
      // USE_EXACT_ALARM (API 33+) is auto-granted, so this call is a no-op there.
      await androidImpl.requestExactAlarmsPermission();
    }
  }

  /// Returns true if exact alarms are permitted on this device.
  static Future<bool> _canUseExactAlarms() async {
    final androidImpl = _notifications
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return false;
    return await androidImpl.canScheduleExactNotifications() ?? false;
  }

  // ── Deadline-eve reminder (fires 1 day before deadline) ──────────────────
  static Future<void> scheduleTaskReminder(AcademicTask task) async {
    final scheduleDate = task.deadline.subtract(const Duration(days: 1));
    if (scheduleDate.isBefore(DateTime.now())) return;

    final exactOk = await _canUseExactAlarms();
    await _notifications.zonedSchedule(
      task.id.hashCode,
      '⏳ AI Потсетник: Рокот е утре!',
      "'${task.title}' треба да се заврши утре. Напиј се вода и започни со мал чекор!",
      tz.TZDateTime.from(scheduleDate, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _taskChannel,
          'Задачи — рок',
          importance: Importance.max,
          priority: Priority.high,
          color: Color(0xFF7C3AED),
        ),
      ),
      androidScheduleMode: exactOk
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── Today's task reminder (fires at the AI-suggested start time) ──────────
  static Future<void> scheduleTodayTaskReminder(AcademicTask task) async {
    final startTime = task.suggestedStartTime;
    if (startTime == null) return;
    if (startTime.isBefore(DateTime.now())) return;

    final exactOk = await _canUseExactAlarms();
    await _notifications.zonedSchedule(
      ('today_${task.id}').hashCode,
      '📚 Време е за задача!',
      "'${task.title}' — AI те потсетува да започнеш сега (${task.suggestedTimeSlot})",
      tz.TZDateTime.from(startTime, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          _todayChannel,
          'Денешни задачи',
          importance: Importance.high,
          priority: Priority.high,
          color: const Color(0xFF7C3AED),
          styleInformation: BigTextStyleInformation(
            "'${task.title}' е закажана за ${task.suggestedTimeSlot}. Подготви се и концентрирај се!",
            summaryText: 'CogniPlan AI',
          ),
        ),
      ),
      androidScheduleMode: exactOk
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── 15-min pre-task motivational reminder ────────────────────────────────
  /// Fires 15 minutes before the task's suggested start time.
  /// Each task gets a unique motivational quote picked by its ID hash.
  static Future<void> schedulePreTaskReminder(AcademicTask task) async {
    final startTime = task.suggestedStartTime;
    if (startTime == null) return;

    final reminderTime = startTime.subtract(const Duration(minutes: 15));
    if (reminderTime.isBefore(DateTime.now())) return;

    // Pick a quote that is unique to this task
    final quoteIndex = task.id.hashCode.abs() % _quotes.length;
    final quote      = _quotes[quoteIndex];

    final exactOk = await _canUseExactAlarms();
    await _notifications.zonedSchedule(
      ('pre15_${task.id}').hashCode,
      '⏰ За 15 мин: ${task.title}',
      quote,
      tz.TZDateTime.from(reminderTime, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          _preTaskChannel,
          'Потсетник 15 мин пред задача',
          channelDescription:
          'Мотивациска нотификација 15 минути пред почетокот на задачата',
          importance: Importance.high,
          priority: Priority.high,
          color: const Color(0xFF7C3AED),
          styleInformation: BigTextStyleInformation(
            quote,
            summaryText: task.suggestedTimeSlot ?? '',
          ),
        ),
      ),
      androidScheduleMode: exactOk
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── Evening summary reminder (fires at 20:00 daily) ───────────────────────
  static Future<void> scheduleEveningReminder(int taskCount) async {
    if (taskCount == 0) return;

    final now = DateTime.now();
    var scheduleDate =
    DateTime(now.year, now.month, now.day, 20, 0);
    if (scheduleDate.isBefore(now)) {
      scheduleDate = scheduleDate.add(const Duration(days: 1));
    }

    final exactOk = await _canUseExactAlarms();
    await _notifications.zonedSchedule(
      99999,
      '🌙 Вечерен преглед',
      'Имаш $taskCount активни задачи. Провери го твојот AI распоред за утре!',
      tz.TZDateTime.from(scheduleDate, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _dailyReportChannel,
          'Вечерен преглед',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          color: Color(0xFF7C3AED),
        ),
      ),
      androidScheduleMode: exactOk
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── Morning capacity report ───────────────────────────────────────────────
  static Future<void> scheduleDailyMorningReport(double energy) async {
    final now = DateTime.now();
    var scheduleDate =
    DateTime(now.year, now.month, now.day, 8, 0);
    if (scheduleDate.isBefore(now)) {
      scheduleDate = scheduleDate.add(const Duration(days: 1));
    }

    final energyPct = (energy * 100).toInt();
    final message = energyPct >= 70
        ? 'Енергијата е висока ($energyPct%). Одличен ден за тешки задачи! 🚀'
        : energyPct >= 40
        ? 'Енергијата е средна ($energyPct%). Работи паметно, прави паузи. 👍'
        : 'Енергијата е ниска ($energyPct%). Фокусирај се само на приоритетите. 😴';

    final exactOk = await _canUseExactAlarms();
    await _notifications.zonedSchedule(
      88888,
      '☀️ Добро утро — CogniPlan AI',
      message,
      tz.TZDateTime.from(scheduleDate, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _dailyReportChannel,
          'Утрински извештај',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          color: Color(0xFF7C3AED),
        ),
      ),
      androidScheduleMode: exactOk
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── Test notification (fires in 5 seconds) ───────────────────────────────
  static Future<void> sendTestNotification() async {
    // Request exact-alarm permission if not yet granted, then pick the right mode.
    final androidImpl = _notifications
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.requestExactAlarmsPermission();
    }
    final exactOk = await _canUseExactAlarms();

    final fireAt = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5));
    await _notifications.zonedSchedule(
      77777,
      '🔔 Тест — нотификациите работат!',
      'Ако ја гледаш оваа порака, CogniPlan AI нотификациите се активни. ✅',
      fireAt,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _taskChannel,
          'Задачи — рок',
          importance: Importance.max,
          priority: Priority.high,
          color: Color(0xFF7C3AED),
        ),
      ),
      androidScheduleMode: exactOk
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // ── Cancel a specific notification ───────────────────────────────────────
  static Future<void> cancelNotification(int id) async {
    await _notifications.cancel(id);
  }

  // ── Cancel all notifications ──────────────────────────────────────────────
  static Future<void> cancelAll() async {
    await _notifications.cancelAll();
  }
}