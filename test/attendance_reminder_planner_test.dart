import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_absensi_app/core/helper/attendance_reminder_planner.dart';

/// Jam dinding WIB, disimpan sebagai DateTime.utc sesuai konvensi planner.
DateTime wib(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h, min);

void main() {
  // 18 Desember 2026 adalah hari Jumat.
  final friday = wib(2026, 12, 18, 6);

  group('isWorkingDay', () {
    test('Senin sampai Jumat adalah hari kerja', () {
      expect(isWorkingDay(wib(2026, 12, 21)), isTrue); // Senin
      expect(isWorkingDay(wib(2026, 12, 25)), isTrue); // Jumat
    });

    test('Sabtu dan Minggu bukan hari kerja', () {
      expect(isWorkingDay(wib(2026, 12, 19)), isFalse); // Sabtu
      expect(isWorkingDay(wib(2026, 12, 20)), isFalse); // Minggu
    });

    test('tanggal libur pada hari kerja bukan hari kerja', () {
      const holidays = {'2026-12-22'}; // Selasa
      expect(isWorkingDay(wib(2026, 12, 22), nonWorkingDates: holidays),
          isFalse);
      expect(isWorkingDay(wib(2026, 12, 23), nonWorkingDates: holidays),
          isTrue);
    });
  });

  group('formatDateKey', () {
    test('menghasilkan yyyy-MM-dd dengan nol di depan', () {
      expect(formatDateKey(wib(2026, 1, 5)), '2026-01-05');
      expect(formatDateKey(wib(2026, 12, 31)), '2026-12-31');
    });
  });

  group('reminderIdFor', () {
    test('id stabil per hari dan jenis pengingat', () {
      expect(reminderIdFor(wib(2026, 12, 21), ReminderKind.checkIn), 202612210);
      expect(
          reminderIdFor(wib(2026, 12, 21), ReminderKind.checkOut), 202612211);
    });
  });

  group('planShiftReminders', () {
    test('tidak membuat pengingat pada akhir pekan', () {
      final slots = planShiftReminders(
        now: friday,
        checkIn: (hour: 8, minute: 0),
        checkOut: (hour: 17, minute: 0),
      );

      final weekendSlots = slots.where((s) {
        final wd = s.shiftDay.weekday;
        return wd == DateTime.saturday || wd == DateTime.sunday;
      });
      expect(weekendSlots, isEmpty);
    });

    test('absen masuk tampil 15 menit sebelum shift, absen pulang tepat waktu',
        () {
      final slots = planShiftReminders(
        now: friday,
        checkIn: (hour: 8, minute: 0),
        checkOut: (hour: 17, minute: 0),
      );

      final mondayIn = slots.firstWhere((s) =>
          s.kind == ReminderKind.checkIn &&
          formatDateKey(s.shiftDay) == '2026-12-21');
      final mondayOut = slots.firstWhere((s) =>
          s.kind == ReminderKind.checkOut &&
          formatDateKey(s.shiftDay) == '2026-12-21');

      expect(mondayIn.fireAt, wib(2026, 12, 21, 7, 45));
      expect(mondayOut.fireAt, wib(2026, 12, 21, 17, 0));
    });

    test('hari libur dilewati, hari kerja lain tetap dijadwalkan', () {
      final slots = planShiftReminders(
        now: friday,
        checkIn: (hour: 8, minute: 0),
        checkOut: (hour: 17, minute: 0),
        nonWorkingDates: const {'2026-12-21'},
      );

      final days = slots.map((s) => formatDateKey(s.shiftDay)).toSet();
      expect(days, isNot(contains('2026-12-21')));
      expect(days, contains('2026-12-22'));
    });

    test('pengingat yang sudah lewat tidak dijadwalkan', () {
      // Senin pukul 09:00: absen masuk (07:45) sudah lewat, absen pulang
      // (17:00) masih akan datang.
      final slots = planShiftReminders(
        now: wib(2026, 12, 21, 9),
        checkIn: (hour: 8, minute: 0),
        checkOut: (hour: 17, minute: 0),
      );

      final mondayFires = slots
          .where((s) => formatDateKey(s.shiftDay) == '2026-12-21')
          .map((s) => s.kind)
          .toList();
      expect(mondayFires, [ReminderKind.checkOut]);
    });

    test('shift lintas hari: absen pulang jatuh pada hari berikutnya', () {
      final slots = planShiftReminders(
        now: friday,
        checkIn: (hour: 22, minute: 0),
        checkOut: (hour: 6, minute: 0),
        checkOutNextDay: true,
      );

      final fridayOut = slots.firstWhere((s) =>
          s.kind == ReminderKind.checkOut &&
          formatDateKey(s.shiftDay) == '2026-12-18');
      expect(fridayOut.fireAt, wib(2026, 12, 19, 6, 0));
    });

    test('jadwal mencakup empat belas hari dan berisi id yang unik', () {
      final slots = planShiftReminders(
        now: friday,
        checkIn: (hour: 8, minute: 0),
        checkOut: (hour: 17, minute: 0),
      );

      // 18 Des (Jumat), 21–25 Des (Sen–Jum), 28–31 Des (Sen–Kam) = 10 hari
      // kerja dalam 14 hari, masing-masing dua pengingat.
      expect(slots, hasLength(20));
      expect(slots.map((s) => s.id).toSet(), hasLength(slots.length));
    });

    test('tanpa jam pulang hanya membuat pengingat masuk', () {
      final slots = planShiftReminders(
        now: friday,
        checkIn: (hour: 8, minute: 0),
      );

      expect(slots.every((s) => s.kind == ReminderKind.checkIn), isTrue);
      expect(slots, hasLength(10));
    });
  });
}
