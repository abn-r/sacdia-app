import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/core/network/interceptors/error_interceptor.dart';
import 'package:sacdia_app/features/activities/data/datasources/activities_remote_data_source.dart';

class _FailingAdapter implements HttpClientAdapter {
  _FailingAdapter(this.respond);

  final Future<ResponseBody> Function(RequestOptions options) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      respond(options);

  @override
  void close({bool force = false}) {}
}

ActivitiesRemoteDataSourceImpl _dataSource(
  Future<ResponseBody> Function(RequestOptions options) respond,
) {
  final dio = Dio()
    ..httpClientAdapter = _FailingAdapter(respond)
    ..interceptors.add(ErrorInterceptor());
  return ActivitiesRemoteDataSourceImpl(dio: dio, baseUrl: 'http://test');
}

void main() {
  test('an unreachable server is a connection error, not a server error',
      () async {
    final dataSource = _dataSource(
      (options) => throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('Connection refused'),
      ),
    );

    await expectLater(
      dataSource.getClubActivities(1),
      throwsA(isA<ConnectionException>()),
    );
  });

  test('a server error stays a server error', () async {
    final dataSource = _dataSource(
      (options) async => ResponseBody.fromString(
        jsonEncode({'message': 'boom'}),
        500,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );

    await expectLater(
      dataSource.getClubActivities(1),
      throwsA(isA<ServerException>()),
    );
  });
}
