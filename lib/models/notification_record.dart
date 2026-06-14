enum NotificationRecordType {
  test,
  deadline,
  todayTask,
  preTask,
  evening,
  morning,
}

class NotificationRecord {
  final String id;
  final String title;
  final String body;
  final DateTime scheduledFor;
  bool isRead;
  final NotificationRecordType type;
  final String? taskTitle;

  NotificationRecord({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledFor,
    this.isRead = false,
    required this.type,
    this.taskTitle,
  });

  bool get isSent => scheduledFor.isBefore(DateTime.now());

  String get typeLabel {
    switch (type) {
      case NotificationRecordType.test:
        return 'Тест';
      case NotificationRecordType.deadline:
        return 'Рок';
      case NotificationRecordType.todayTask:
        return 'Денешна задача';
      case NotificationRecordType.preTask:
        return '15 мин потсетник';
      case NotificationRecordType.evening:
        return 'Вечерен преглед';
      case NotificationRecordType.morning:
        return 'Утрински извештај';
    }
  }
}