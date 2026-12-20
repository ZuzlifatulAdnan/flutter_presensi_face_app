/// Format jarak untuk tampilan: `120 m`, `999 m`, `1,0 km`, `11,8 km`.
///
/// Pembulatan dilakukan dulu sebelum memilih satuan, supaya 999,6 m tidak
/// tampil sebagai "1000 m".
String formatDistance(double meters) {
  final rounded = meters.round();
  if (rounded < 1000) return '$rounded m';
  return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}
