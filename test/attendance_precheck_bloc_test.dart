import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_absensi_app/data/datasources/attendance_remote_datasource.dart';
import 'package:flutter_absensi_app/data/models/response/attendance_precheck_model.dart';
import 'package:flutter_absensi_app/presentation/home/bloc/attendance_precheck/attendance_precheck_bloc.dart';

/// Datasource palsu yang menahan setiap respons sampai test melepasnya.
class _ScriptedDatasource extends AttendanceRemoteDatasource {
  final List<Completer<Either<String, AttendancePreCheck>>> requests = [];

  @override
  Future<Either<String, AttendancePreCheck>> preCheck({
    double? latitude,
    double? longitude,
  }) {
    final completer = Completer<Either<String, AttendancePreCheck>>();
    requests.add(completer);
    return completer.future;
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('respons lama yang datang terlambat tidak menimpa respons baru',
      () async {
    final datasource = _ScriptedDatasource();
    final bloc = AttendancePrecheckBloc(datasource);
    addTearDown(bloc.close);

    // Permintaan pertama memakai GPS lama, kedua memakai GPS terbaru.
    bloc.add(const AttendancePrecheckEvent.fetch(latitude: -6.1));
    bloc.add(const AttendancePrecheckEvent.fetch(latitude: -6.2));
    await _settle();
    expect(datasource.requests, hasLength(2));

    // Respons terbaru tiba lebih dulu, lalu respons lama menyusul.
    datasource.requests[1]
        .complete(const Right(AttendancePreCheck(date: 'terbaru')));
    await _settle();
    datasource.requests[0]
        .complete(const Right(AttendancePreCheck(date: 'lama')));
    await _settle();

    final shownDate = bloc.state.maybeWhen(
      loaded: (data, _) => data.date,
      orElse: () => null,
    );
    expect(shownDate, 'terbaru');
  });
}
