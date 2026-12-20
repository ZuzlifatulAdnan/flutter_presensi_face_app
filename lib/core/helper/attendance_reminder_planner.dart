/// Aturan jadwal pengingat absen yang murni (tanpa plugin notifikasi), supaya
/// aturan hari kerja bisa diuji tanpa perangkat.
///
/// Semua [DateTime] di berkas ini adalah jam dinding WIB yang disimpan sebagai
/// `DateTime.utc` hanya untuk aritmetika tanggal. Dengan begitu zona waktu
/// perangkat dan pergeseran jam (DST) tidak ikut memengaruhi hasilnya.
library;

/// Jumlah hari ke depan yang dijadwalkan. Jadwal diperbarui setiap aplikasi
/// dibuka, jadi pengingat tetap terjaga selama pengguna membuka aplikasi
/// setidaknya sekali dalam rentang ini.
const int reminderHorizonDays = 14;

/// Jenis pengingat: absen masuk (sebelum shift mulai) atau absen pulang
/// (saat shift selesai).
enum ReminderKind { checkIn, checkOut }

/// Satu pengingat yang akan dijadwalkan.
class ReminderSlot {
  const ReminderSlot({
    required this.id,
    required this.kind,
    required this.shiftDay,
    required this.fireAt,
  });

  /// Id notifikasi yang stabil untuk (hari shift, jenis), sehingga pengingat
  /// tertentu bisa dibatalkan tepat sasaran.
  final int id;
  final ReminderKind kind;

  /// Hari kerja tempat shift ini berlangsung (menentukan hari libur).
  final DateTime shiftDay;

  /// Waktu notifikasi akan tampil.
  final DateTime fireAt;
}

/// Tanggal `yyyy-MM-dd` untuk [day]. Dipakai sebagai kunci hari libur.
String formatDateKey(DateTime day) {
  final y = day.year.toString().padLeft(4, '0');
  final m = day.month.toString().padLeft(2, '0');
  final d = day.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Id notifikasi untuk [shiftDay] dan [kind]. Contoh: 2026-12-21 absen masuk
/// menjadi 202612210, absen pulang 202612211.
int reminderIdFor(DateTime shiftDay, ReminderKind kind) {
  final dateNumber =
      shiftDay.year * 10000 + shiftDay.month * 100 + shiftDay.day;
  return dateNumber * 10 + kind.index;
}

/// Hari kerja = Senin sampai Jumat dan bukan tanggal libur.
///
/// Akhir pekan mengikuti aturan server (`Carbon::isWeekend`, Sabtu dan
/// Minggu). [nonWorkingDates] berisi tanggal `yyyy-MM-dd` untuk libur nasional
/// atau libur perusahaan.
bool isWorkingDay(DateTime day, {Set<String> nonWorkingDates = const {}}) {
  final isWeekend =
      day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;
  if (isWeekend) return false;
  return !nonWorkingDates.contains(formatDateKey(day));
}

/// Menyusun daftar pengingat untuk [reminderHorizonDays] hari mulai dari
/// hari ini.
///
/// - Pengingat hanya dibuat pada hari kerja, berdasarkan hari shift.
/// - Absen masuk tampil [leadMinutes] menit sebelum [checkIn].
/// - Absen pulang tampil tepat pada [checkOut]. Jika [checkOutNextDay] true
///   (shift lintas hari), pengingat pulang jatuh pada hari berikutnya.
/// - Pengingat yang waktunya sudah lewat tidak dibuat.
///
/// [now] adalah jam dinding WIB saat ini.
List<ReminderSlot> planShiftReminders({
  required DateTime now,
  ({int hour, int minute})? checkIn,
  ({int hour, int minute})? checkOut,
  bool checkOutNextDay = false,
  Set<String> nonWorkingDates = const {},
  int leadMinutes = 15,
  int horizonDays = reminderHorizonDays,
}) {
  final slots = <ReminderSlot>[];
  final nowWall = DateTime.utc(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute,
    now.second,
  );
  final today = DateTime.utc(now.year, now.month, now.day);

  for (var offset = 0; offset < horizonDays; offset++) {
    final shiftDay = today.add(Duration(days: offset));
    if (!isWorkingDay(shiftDay, nonWorkingDates: nonWorkingDates)) continue;

    if (checkIn != null) {
      final fireAt = DateTime.utc(
        shiftDay.year,
        shiftDay.month,
        shiftDay.day,
        checkIn.hour,
        checkIn.minute,
      ).subtract(Duration(minutes: leadMinutes));
      if (fireAt.isAfter(nowWall)) {
        slots.add(ReminderSlot(
          id: reminderIdFor(shiftDay, ReminderKind.checkIn),
          kind: ReminderKind.checkIn,
          shiftDay: shiftDay,
          fireAt: fireAt,
        ));
      }
    }

    if (checkOut != null) {
      final fireAt = DateTime.utc(
        shiftDay.year,
        shiftDay.month,
        shiftDay.day + (checkOutNextDay ? 1 : 0),
        checkOut.hour,
        checkOut.minute,
      );
      if (fireAt.isAfter(nowWall)) {
        slots.add(ReminderSlot(
          id: reminderIdFor(shiftDay, ReminderKind.checkOut),
          kind: ReminderKind.checkOut,
          shiftDay: shiftDay,
          fireAt: fireAt,
        ));
      }
    }
  }

  return slots;
}
