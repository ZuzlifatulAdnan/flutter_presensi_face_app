import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_absensi_app/data/models/response/attendance_precheck_model.dart';
import 'package:flutter_absensi_app/data/models/response/attendance_summary_model.dart';

void main() {
  test('by_work_mode hanya memakai kunci mode yang dikenal', () {
    final summary = AttendanceSummary.fromMap({
      'year': 2026,
      'month': 12,
      'by_work_mode': {'wfo': 5, 'WFH': 2, 'kantor_baru': 9},
    });

    // Kunci asing tidak boleh menimpa hitungan WFO.
    expect(summary.byWorkMode, {WorkMode.wfo: 5, WorkMode.wfh: 2});
  });
}
