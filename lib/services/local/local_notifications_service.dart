import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Dịch vụ thông báo local cho Android bằng `flutter_local_notifications`.
/// Hiện tại dùng để hiển thị nhắc lịch theo đúng giờ người dùng cấu hình trong Settings.
class LocalNotificationsService {
  LocalNotificationsService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  // Notification IDs (cần cố định để update/cancel đúng).
  static const int _idMorning = 1;
  static const int _idExpense = 2;
  static const int _idWeekly = 3;
  static const int _idBudget = 4;

  static const AndroidNotificationDetails _detailsMorning =
      AndroidNotificationDetails(
    'notif_finance_default',
    'Thông báo tài chính',
    channelDescription: 'Nhắc nhở ghi chi tiêu và cảnh báo ngân sách',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationDetails _detailsExpense =
      AndroidNotificationDetails(
    'notif_finance_default',
    'Thông báo tài chính',
    channelDescription: 'Nhắc nhở ghi chi tiêu',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationDetails _detailsWeekly =
      AndroidNotificationDetails(
    'notif_finance_default',
    'Thông báo tài chính',
    channelDescription: 'Tóm tắt chi tiêu tuần',
    importance: Importance.max,
    priority: Priority.high,
    playSound: false,
    enableVibration: false,
  );

  static const AndroidNotificationDetails _detailsBudget =
      AndroidNotificationDetails(
    'notif_finance_default',
    'Thông báo tài chính',
    channelDescription: 'Cảnh báo ngân sách',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );

  static Future<void> init() async {
    if (_initialized) return;

    // Thiết lập timezone để schedule đúng giờ.
    tzdata.initializeTimeZones();
    // Dự án hiện hướng tới người dùng VN, dùng fixed timezone để ổn định.
    tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(settings: initSettings);

    // Request quyền hiển thị notification cho Android 13+ (nếu cần).
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();

    _initialized = true;
  }

  static Future<void> scheduleAll({
    required bool morningEnabled,
    required TimeOfDay morningTime,
    required bool expenseEnabled,
    required TimeOfDay expenseTime,
    required bool weeklyEnabled,
    required bool budgetEnabled,
    required int budgetThresholdPercent,
  }) async {
    await init();

    // Huỷ tất cả notification đã lên lịch để tránh trùng.
    await _plugin.cancelAllPendingNotifications();

    // Android 12+ có thể chặn "exact alarms" (exact_alarms_not_permitted).
    // Vì mục tiêu của app là nhắc nhở (không cần chính xác từng giây),
    // dùng inexactAllowWhileIdle để tránh yêu cầu quyền đặc biệt.
    const scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;

    if (morningEnabled) {
      final scheduled = _nextInstanceAt(morningTime);
      try {
        await _plugin.zonedSchedule(
          id: _idMorning,
          scheduledDate: scheduled,
          notificationDetails:
              const NotificationDetails(android: _detailsMorning),
          androidScheduleMode: scheduleMode,
          title: 'Chào buổi sáng!',
          body: 'Đừng quên lên kế hoạch hôm nay và ghi chi tiêu sau nhé.',
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } catch (_) {
        // Không crash app nếu thiết bị chặn schedule.
      }
    }

    if (expenseEnabled) {
      final scheduled = _nextInstanceAt(expenseTime);
      try {
        await _plugin.zonedSchedule(
          id: _idExpense,
          scheduledDate: scheduled,
          notificationDetails:
              const NotificationDetails(android: _detailsExpense),
          androidScheduleMode: scheduleMode,
          title: 'Nhắc ghi chi tiêu',
          body:
              'Đã đến giờ ghi chi tiêu tối. Mở app và cập nhật giao dịch nhé.',
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } catch (_) {}
    }

    if (weeklyEnabled) {
      final scheduled = _nextSundayAt(expenseTime);
      try {
        await _plugin.zonedSchedule(
          id: _idWeekly,
          scheduledDate: scheduled,
          notificationDetails:
              const NotificationDetails(android: _detailsWeekly),
          androidScheduleMode: scheduleMode,
          title: 'Tóm tắt chi tiêu tuần',
          body: 'Kiểm tra nhanh tổng chi tiêu trong tuần vừa rồi.',
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      } catch (_) {}
    }

    if (budgetEnabled) {
      // MVP: hiển thị nhắc nhở theo lịch để user tự kiểm tra Budgets.
      final scheduled = _nextInstanceAt(expenseTime);
      try {
        await _plugin.zonedSchedule(
          id: _idBudget,
          scheduledDate: scheduled,
          notificationDetails:
              const NotificationDetails(android: _detailsBudget),
          androidScheduleMode: scheduleMode,
          title: 'Cảnh báo ngân sách',
          body:
              'Bạn đã bật cảnh báo ngân sách (ngưỡng $budgetThresholdPercent%). Hãy kiểm tra màn Ngân sách.',
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } catch (_) {}
    }
  }

  /// Dùng để test nhanh: bấm là thấy thông báo ngay (không phụ thuộc schedule/alarm).
  static Future<void> showTestNow() async {
    await init();
    await _plugin.show(
      id: 999,
      title: 'Test thông báo',
      body: 'Nếu bạn thấy cái này là notification đã hoạt động.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'notif_finance_default',
          'Thông báo tài chính',
          channelDescription: 'Nhắc nhở ghi chi tiêu và cảnh báo ngân sách',
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
    );
  }

  static tz.TZDateTime _nextInstanceAt(TimeOfDay time) {
    final now = tz.TZDateTime.now(tz.local);

    // Lưu ý: TimeOfDay chỉ có precision đến phút. Nếu hiện tại đã qua giây
    // trong cùng phút đó, candidate sẽ rơi vào "quá khứ" và có thể bị đẩy sang ngày hôm sau.
    // Vì vậy, luôn đảm bảo candidate > now.
    var candidate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
      // set giây bằng "hiện tại" để ít bị lệch; nếu <= now thì +1 phút bên dưới.
      now.second,
    );

    if (!candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(minutes: 1));
    }
    return candidate;
  }

  static tz.TZDateTime _nextSundayAt(TimeOfDay time) {
    final now = tz.TZDateTime.now(tz.local);
    // Dart: weekday 1..7 (1=Mon, 7=Sun)
    final int daysToSunday = (DateTime.sunday - now.weekday + 7) % 7;
    var candidate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
      now.second,
    ).add(Duration(days: daysToSunday));

    if (daysToSunday == 0 && !candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 7));
    } else if (candidate.isBefore(now) || candidate.isAtSameMomentAs(now)) {
      candidate = candidate.add(const Duration(days: 7));
    }

    return candidate;
  }
}

