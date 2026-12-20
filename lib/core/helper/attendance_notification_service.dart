import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'attendance_reminder_planner.dart';

/// Pengingat absen masuk dan pulang sesuai shift kerja.
/// - Absen masuk: 15 menit sebelum jam mulai shift.
/// - Absen pulang: tepat pada jam selesai shift.
/// - Hanya pada hari kerja. Akhir pekan dan hari libur dilewati.
class AttendanceNotificationService {
  static final AttendanceNotificationService _instance =
      AttendanceNotificationService._internal();
  factory AttendanceNotificationService() => _instance;
  AttendanceNotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'attendance_reminder';
  static const String _channelName = 'Pengingat Absen';
  static const String _channelDesc =
      'Notifikasi pengingat absen masuk dan pulang sesuai hari kerja dan shift';
  static const String _zoneName = 'Asia/Jakarta';

  static const String _payloadCheckIn = 'shift_check_in_reminder';
  static const String _payloadCheckOut = 'shift_check_out_reminder';

  /// Id lama dari versi yang menjadwalkan pengulangan harian. Ikut dibatalkan
  /// supaya tidak ada pengingat lama yang tertinggal setelah pembaruan.
  static const List<int> _legacyIds = [1001, 1002];

  bool _initialized = false;

  /// Inisialisasi plugin notifikasi. Dipanggil sekali di main().
  Future<void> initialize() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(_zoneName));

    const androidSettings =
        AndroidInitializationSettings('@mipmap/launcher_icon');

    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (details) {
        debugPrint('Notifikasi diklik: ${details.payload}');
      },
    );

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      if (androidPlugin != null) {
        await _requestExactAlarmOnce(androidPlugin);
      }
    }

    _initialized = true;
    debugPrint('[AttendanceNotification] Initialized');
  }

  static const String _exactPromptKey = 'exact_alarm_prompted';

  /// Izin alarm presisi hanya diminta sekali. Di Android 12+ permintaan ini
  /// membuka layar pengaturan sistem, jadi tidak boleh muncul setiap aplikasi
  /// dibuka. Jika ditolak, pengingat tetap dijadwalkan dengan mode inexact.
  Future<void> _requestExactAlarmOnce(
    AndroidFlutterLocalNotificationsPlugin androidPlugin,
  ) async {
    if (await androidPlugin.canScheduleExactNotifications() == true) return;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_exactPromptKey) == true) return;
    await prefs.setBool(_exactPromptKey, true);

    await androidPlugin.requestExactAlarmsPermission();
  }

  /// Jadwalkan ulang pengingat untuk [reminderHorizonDays] hari ke depan.
  ///
  /// Pengingat lama dibatalkan dulu, lalu dibuat ulang sesuai hari kerja.
  /// [shiftStartTime] dan [shiftEndTime] menerima format apa pun yang memuat
  /// pola "HH:mm". [shiftCrossDay] menandai shift yang selesai pada hari
  /// berikutnya. [nonWorkingDates] berisi tanggal `yyyy-MM-dd` yang libur.
  ///
  /// Fungsi ini tidak pernah melempar error. Splash dan login memanggilnya,
  /// dan kegagalan di sini tidak boleh menghentikan alur masuk.
  Future<void> scheduleShiftReminder({
    required String shiftStartTime,
    String? shiftEndTime,
    String shiftName = 'Shift Kerja',
    bool shiftCrossDay = false,
    Set<String> nonWorkingDates = const {},
  }) async {
    try {
      if (!_initialized) await initialize();
      await cancelShiftReminder();

      final start = _parseTimeString(shiftStartTime);
      if (start == null) {
        debugPrint(
            '[AttendanceNotification] Gagal parse jam masuk: $shiftStartTime');
      }

      final end = (shiftEndTime == null || shiftEndTime.isEmpty)
          ? null
          : _parseTimeString(shiftEndTime);
      if (shiftEndTime != null && shiftEndTime.isNotEmpty && end == null) {
        debugPrint(
            '[AttendanceNotification] Gagal parse jam pulang: $shiftEndTime');
      }

      final slots = planShiftReminders(
        now: _jakartaNow(),
        checkIn: start,
        checkOut: end,
        checkOutNextDay: shiftCrossDay,
        nonWorkingDates: nonWorkingDates,
      );

      for (final slot in slots) {
        final clock =
            slot.kind == ReminderKind.checkIn ? start : end;
        if (clock == null) continue;
        await _scheduleSlot(slot, shiftName: shiftName, clock: clock);
      }

      debugPrint(
          '[AttendanceNotification] ${slots.length} pengingat dijadwalkan');
    } catch (e, stack) {
      debugPrint('[AttendanceNotification] gagal menjadwalkan: $e\n$stack');
    }
  }

  /// Batalkan semua pengingat absen yang sudah dijadwalkan. Dipakai saat
  /// keluar dari akun atau saat sesi berakhir.
  Future<void> cancelShiftReminder() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final request in pending) {
        if (request.payload == _payloadCheckIn ||
            request.payload == _payloadCheckOut) {
          await _plugin.cancel(id: request.id);
        }
      }
      for (final id in _legacyIds) {
        await _plugin.cancel(id: id);
      }
      debugPrint('[AttendanceNotification] Jadwal notifikasi dibatalkan');
    } catch (e) {
      debugPrint('[AttendanceNotification] gagal membatalkan jadwal: $e');
    }
  }

  /// Batalkan pengingat yang tidak diperlukan lagi setelah absen tercatat.
  /// Absen pulang juga membatalkan pengingat pulang hari sebelumnya, karena
  /// bisa saja berasal dari shift lintas hari.
  Future<void> cancelRecordedReminder({required bool isCheckIn}) async {
    try {
      if (!_initialized) await initialize();
      final today = _jakartaToday();
      final kind = isCheckIn ? ReminderKind.checkIn : ReminderKind.checkOut;

      await _plugin.cancel(id: reminderIdFor(today, kind));
      if (!isCheckIn) {
        final yesterday = today.subtract(const Duration(days: 1));
        await _plugin.cancel(id: reminderIdFor(yesterday, kind));
      }
    } catch (e) {
      debugPrint('[AttendanceNotification] gagal membatalkan pengingat: $e');
    }
  }

  Future<void> _scheduleSlot(
    ReminderSlot slot, {
    required String shiftName,
    required ({int hour, int minute}) clock,
  }) async {
    final isCheckIn = slot.kind == ReminderKind.checkIn;
    final location = tz.getLocation(_zoneName);
    final fireAt = tz.TZDateTime(
      location,
      slot.fireAt.year,
      slot.fireAt.month,
      slot.fireAt.day,
      slot.fireAt.hour,
      slot.fireAt.minute,
    );

    final time = _formatHHmm(clock.hour, clock.minute);
    final title = isCheckIn
        ? '⏰ Pengingat Absen Masuk'
        : '🚪 Pengingat Absen Pulang';
    final body = isCheckIn
        ? '$shiftName dimulai pukul $time. '
            'Segera lakukan absen masuk agar tidak terlambat!'
        : '$shiftName selesai pukul $time. '
            'Jangan lupa lakukan absen pulang!';
    final payload = isCheckIn ? _payloadCheckIn : _payloadCheckOut;

    try {
      await _zonedSchedule(
        id: slot.id,
        title: title,
        body: body,
        fireAt: fireAt,
        payload: payload,
        scheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } on PlatformException catch (e) {
      // Izin exact alarm bisa ditolak di Android 12 ke atas. Pengingat tetap
      // dijadwalkan dengan mode hemat, jadi bisa sedikit mundur tetapi tidak
      // hilang.
      debugPrint(
          '[AttendanceNotification] exact alarm ditolak (${e.code}), pakai mode hemat');
      await _zonedSchedule(
        id: slot.id,
        title: title,
        body: body,
        fireAt: fireAt,
        payload: payload,
        scheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  Future<void> _zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime fireAt,
    required String payload,
    required AndroidScheduleMode scheduleMode,
  }) async {
    final vibrationPattern = Int64List.fromList([0, 500, 200, 500, 200, 500]);

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound('notif_absen'),
      enableVibration: true,
      vibrationPattern: vibrationPattern,
      icon: '@mipmap/launcher_icon',
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/launcher_icon'),
      color: const Color(0xFF1e3c72),
      ticker: 'Pengingat Absen',
      fullScreenIntent: false,
    );

    const darwinDetails = DarwinNotificationDetails(
      sound: 'notif_absen.mp3',
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: fireAt,
      notificationDetails: notificationDetails,
      androidScheduleMode: scheduleMode,
      payload: payload,
    );

    debugPrint(
        '[AttendanceNotification] id=$id dijadwalkan pada $fireAt');
  }

  /// Jam dinding WIB saat ini, disimpan sebagai `DateTime.utc` (lihat
  /// attendance_reminder_planner.dart).
  DateTime _jakartaNow() {
    final now = tz.TZDateTime.now(tz.getLocation(_zoneName));
    return DateTime.utc(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
    );
  }

  DateTime _jakartaToday() {
    final now = _jakartaNow();
    return DateTime.utc(now.year, now.month, now.day);
  }

  /// Ekstrak jam & menit lokal dari string apa pun.
  /// Diutamakan regex HH:mm supaya tidak salah ketika backend mengirim ISO 8601
  /// dengan offset +07:00 (DateTime.parse otomatis normalisasi ke UTC, sehingga
  /// .hour jadi mundur 7 jam).
  static ({int hour, int minute})? _parseTimeString(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(trimmed);
    if (m != null) {
      final h = int.tryParse(m.group(1)!);
      final mi = int.tryParse(m.group(2)!);
      if (h != null && mi != null && h >= 0 && h < 24 && mi >= 0 && mi < 60) {
        return (hour: h, minute: mi);
      }
    }

    final dt = DateTime.tryParse(trimmed)?.toLocal();
    if (dt != null) return (hour: dt.hour, minute: dt.minute);

    return null;
  }

  static String _formatHHmm(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}
