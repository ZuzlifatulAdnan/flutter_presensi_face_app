import 'dart:convert';
import 'dart:developer' as developer;

import 'package:dartz/dartz.dart';
import 'package:flutter_absensi_app/core/constants/variables.dart';
import 'package:flutter_absensi_app/data/datasources/auth_local_datasource.dart';
import 'package:flutter_absensi_app/data/models/response/overtime_response_model.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

/// Pesan untuk kegagalan jaringan (offline, DNS, timeout). Tanpa ini bloc
/// tidak menerima apa pun dan tombol akan berputar selamanya.
const String _networkError =
    'Tidak dapat terhubung ke server. Periksa koneksi Anda.';

const Duration _requestTimeout = Duration(seconds: 30);

/// Unggahan dokumen butuh waktu lebih lama daripada request JSON biasa.
const Duration _uploadTimeout = Duration(seconds: 90);

Map<String, String> _jsonHeaders(String? token) => {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

class OvertimeRemoteDatasource {
  Future<Either<String, OvertimeResponseModel>> getOvertimes({
    String? month,
  }) async {
    final authData = await AuthLocalDatasource().getAuthData();
    final url = month != null
        ? Uri.parse('${Variables.baseUrl}/api/overtimes?month=$month')
        : Uri.parse('${Variables.baseUrl}/api/overtimes');

    final http.Response response;
    try {
      response = await http
          .get(url, headers: _jsonHeaders(authData?.token))
          .timeout(_requestTimeout);
    } catch (_) {
      return const Left(_networkError);
    }

    if (response.statusCode == 200) {
      return Right(OvertimeResponseModel.fromJson(response.body));
    } else {
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return Left(decoded['message']?.toString() ?? 'Failed to get overtimes');
      } catch (_) {
        return const Left('Failed to get overtimes');
      }
    }
  }

  Future<Either<String, OvertimeStatusResponseModel>>
      getOvertimeStatus() async {
    final authData = await AuthLocalDatasource().getAuthData();
    final url = Uri.parse('${Variables.baseUrl}/api/overtime-status');

    final http.Response response;
    try {
      response = await http
          .get(url, headers: _jsonHeaders(authData?.token))
          .timeout(_requestTimeout);
    } catch (_) {
      return const Left(_networkError);
    }

    if (response.statusCode == 200) {
      return Right(OvertimeStatusResponseModel.fromJson(response.body));
    } else {
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return Left(
            decoded['message']?.toString() ?? 'Failed to get overtime status');
      } catch (_) {
        return const Left('Failed to get overtime status');
      }
    }
  }

  Future<Either<String, OvertimeSingleResponseModel>> startOvertime({
    String? notes,
    String? reason,
    XFile? startDocumentPath,
  }) async {
    try {
      final authData = await AuthLocalDatasource().getAuthData();
      final url = Uri.parse('${Variables.baseUrl}/api/start-overtime');

      // Log ringkas. Token dan isi respons sengaja tidak dicatat.
      developer.log(
        '🚀 START OVERTIME REQUEST',
        name: 'OvertimeRemoteDatasource',
      );
      developer.log('URL: $url', name: 'OvertimeRemoteDatasource');
      developer.log(
        'Document: ${startDocumentPath != null ? startDocumentPath.name : "null"}',
        name: 'OvertimeRemoteDatasource',
      );

      var request = http.MultipartRequest('POST', url);
      request.headers['Accept'] = 'application/json';
      request.headers['Authorization'] = 'Bearer ${authData?.token}';

      if (notes != null && notes.isNotEmpty) {
        request.fields['notes'] = notes;
      }
      if (reason != null && reason.isNotEmpty) {
        request.fields['reason'] = reason;
      }
      if (startDocumentPath != null) {
        final file = await http.MultipartFile.fromPath(
          'start_document_path',
          startDocumentPath.path,
        );
        request.files.add(file);
        developer.log(
          'Added file: ${file.filename} (${file.length} bytes)',
          name: 'OvertimeRemoteDatasource',
        );
      }

      final streamedResponse = await request.send().timeout(_uploadTimeout);
      final response = await http.Response.fromStream(streamedResponse)
          .timeout(_uploadTimeout);

      developer.log(
        'Response Status: ${response.statusCode}',
        name: 'OvertimeRemoteDatasource',
      );

      if (response.statusCode == 201) {
        return Right(OvertimeSingleResponseModel.fromJson(response.body));
      } else {
        try {
          final decoded = jsonDecode(response.body) as Map<String, dynamic>;
          final errorMessage =
              decoded['message']?.toString() ?? 'Gagal memulai lembur.';
          return Left(errorMessage);
        } catch (e) {
          developer.log(
            'Failed to parse error response: $e',
            name: 'OvertimeRemoteDatasource',
          );
          return const Left('Gagal memulai lembur.');
        }
      }
    } catch (e, stackTrace) {
      developer.log(
        'EXCEPTION: $e',
        name: 'OvertimeRemoteDatasource',
        error: e,
        stackTrace: stackTrace,
      );
      return const Left(
        'Gagal mengirim pengajuan lembur. Periksa koneksi Anda lalu coba lagi.',
      );
    }
  }

  Future<Either<String, OvertimeSingleResponseModel>> endOvertime({
    required int id,
    String? reason,
  }) async {
    final authData = await AuthLocalDatasource().getAuthData();
    final url = Uri.parse('${Variables.baseUrl}/api/end-overtime');

    final body = {
      'id': id,
      if (reason != null) 'reason': reason,
    };

    final http.Response response;
    try {
      response = await http
          .post(
            url,
            headers: _jsonHeaders(authData?.token),
            body: jsonEncode(body),
          )
          .timeout(_requestTimeout);
    } catch (_) {
      return const Left(_networkError);
    }

    if (response.statusCode == 200) {
      return Right(OvertimeSingleResponseModel.fromJson(response.body));
    } else {
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return Left(decoded['message']?.toString() ?? 'Failed to end overtime');
      } catch (_) {
        return const Left('Failed to end overtime');
      }
    }
  }
}
