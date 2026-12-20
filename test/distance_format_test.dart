import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_absensi_app/core/helper/distance_format.dart';

void main() {
  group('formatDistance', () {
    test('meter dibulatkan ke bilangan bulat', () {
      expect(formatDistance(0), '0 m');
      expect(formatDistance(120.4), '120 m');
      expect(formatDistance(999.4), '999 m');
    });

    test('999,5 m tidak tampil sebagai "1000 m"', () {
      expect(formatDistance(999.5), '1,0 km');
    });

    test('1000 m ke atas tampil dalam km dengan koma desimal', () {
      expect(formatDistance(1000), '1,0 km');
      expect(formatDistance(11800), '11,8 km');
    });
  });
}
