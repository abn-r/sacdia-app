import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/features/qr/data/datasources/qr_remote_data_source.dart';
import 'package:sacdia_app/features/qr/presentation/views/qr_scanner_view.dart';

import '../../support/http_adapters.dart';

void main() {
  test('maps connection errors to the generic network message', () {
    expect(
      qrScanErrorMessageKey(ConnectionException(message: 'timeout')),
      'common.error_network',
    );
  });

  test('a scan before the day of the activity says why', () async {
    final dio = Dio()
      ..httpClientAdapter = JsonAdapter(409, {
        'code': 'ACTIVITY_ATTENDANCE_NOT_OPEN',
        'message': 'Not open',
      });
    final source = QrRemoteDataSourceImpl(dio: dio, baseUrl: 'http://x');

    Object? error;
    try {
      await source.validateToken(token: 't', activityId: 1);
    } catch (e) {
      error = e;
    }

    expect(
      qrScanErrorMessageKey(error!),
      'errors.activity_attendance_not_open',
    );
  });

  test('a scan without connection says so', () async {
    final dio = Dio()
      ..httpClientAdapter = ErrorAdapter(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );
    final source = QrRemoteDataSourceImpl(dio: dio, baseUrl: 'http://x');

    Object? error;
    try {
      await source.validateToken(token: 't');
    } catch (e) {
      error = e;
    }

    expect(qrScanErrorMessageKey(error!), 'common.error_network');
  });

  test('maps functional scan errors to a safe generic scan message', () {
    expect(
      qrScanErrorMessageKey(ServerException(message: 'Forbidden', code: 403)),
      'qr.errors.scan_failed',
    );
    expect(
      qrScanErrorMessageKey(Exception('boom')),
      'qr.errors.scan_failed',
    );
  });
}
