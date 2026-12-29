import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class AppNotifications {
  AppNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    if (kIsWeb) return;
    tz_data.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    try {
      await _plugin.initialize(settings);
    } catch (_) {}
  }

  static Future<void> scheduleReminder(String time, bool enabled) async {
    if (kIsWeb) return;
    try {
      await _plugin.cancel(1001);
      if (!enabled) return;
      final parts = time.split(':');
      final hour = int.tryParse(parts.first) ?? 20;
      final minute = int.tryParse(parts.last) ?? 0;
      final now = tz.TZDateTime.now(tz.local);
      var scheduled = tz.TZDateTime(
          tz.local, now.year, now.month, now.day, hour, minute);
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        1001,
        'RF Uangku',
        'Jangan lupa catat pengeluaran hari ini.',
        scheduled,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'rf_uangku_reminder',
            'Pengingat harian',
            channelDescription: 'Pengingat mencatat transaksi',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {}
  }

  static Future<void> showBankNotif(String title, String body) async {
    if (kIsWeb) return;
    try {
      await _plugin.show(
        2001,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'rf_uangku_bank',
            'Notifikasi transaksi',
            channelDescription: 'Transaksi terdeteksi dari notifikasi bank',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
      );
    } catch (_) {}
  }
}
