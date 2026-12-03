import 'dart:io';

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/errors/business_error.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/utils/app_logger.dart';
import '../models/activity_model.dart';
import '../models/attendance_model.dart';
import '../models/club_section_model.dart';
import '../../domain/entities/activity_rsvp.dart';
import '../../domain/entities/create_activity_request.dart';
import '../../domain/entities/activity_series.dart';

/// Interfaz para la fuente de datos remota de actividades
abstract class ActivitiesRemoteDataSource {
  Future<List<ActivityModel>> getClubActivities(
    int clubId, {
    int? clubTypeId,
    int? seriesId,
    CancelToken? cancelToken,
  });
  Future<ActivityModel> getActivityById(
    int activityId, {
    CancelToken? cancelToken,
  });
  Future<ActivityModel> createActivity({
    required int clubId,
    required CreateActivityRequest request,
  });
  Future<ActivityModel> updateActivity({
    required int activityId,
    String? name,
    String? description,
    double? lat,
    double? long,
    String? activityTime,
    String? activityDate,
    String? activityEndDate,
    String? activityPlace,
    int? platform,
    int? activityTypeId,
    String? linkMeet,
    bool? active,
    Set<String> clearFields = const {},
    List<int>? clubSectionIds,
    String? image,
    String? audience,
    List<int>? classes,
  });
  Future<void> deleteActivity(int activityId);
  Future<List<AttendanceModel>> getActivityAttendance(
    int activityId, {
    CancelToken? cancelToken,
  });
  Future<int> registerAttendance(int activityId, List<String> userIds);
  Future<MyActivityRsvp> getMyRsvp(int activityId);
  Future<String> setMyRsvp(int activityId, String status);
  Future<List<AttendanceRosterMember>> getAttendanceRoster(int activityId);

  /// Sube una imagen para la actividad y devuelve la URL firmada resultante.
  Future<String> uploadActivityImage(int activityId, File imageFile);

  /// Obtiene las secciones de un club (para el picker de actividades conjuntas).
  /// Llama a GET /api/v1/clubs/:clubId/sections
  Future<List<ClubSectionModel>> getClubSections(
    int clubId, {
    CancelToken? cancelToken,
  });

  Future<ActivitySeriesPreview> previewActivitySeries({
    required int clubId,
    required CreateActivityRequest request,
  });

  Future<CreateActivitySeriesResult> createActivitySeries({
    required int clubId,
    required CreateActivityRequest request,
  });

  Future<ActivitySeriesSummary> getActivitySeries(int seriesId);

  Future<int> cancelFutureActivitySeries(int seriesId);

  Future<int> extendActivitySeries({
    required int seriesId,
    required String until,
  });
}

/// Implementación de la fuente de datos remota de actividades
class ActivitiesRemoteDataSourceImpl implements ActivitiesRemoteDataSource {
  final Dio _dio;
  final String _baseUrl;

  static const _tag = 'ActivitiesDS';

  ActivitiesRemoteDataSourceImpl({
    required Dio dio,
    required String baseUrl,
  })  : _dio = dio,
        _baseUrl = baseUrl;

  /// No network or server unreachable: rethrow it as a [ConnectionException]
  /// so the screens can say they are offline instead of a generic error.
  /// Every other error goes on to each method's own mapping.
  void _rethrowIfOffline(Object error) {
    if (error is ConnectionException) throw error;
    if (error is DioException) {
      final classified = businessErrorFrom(error);
      if (classified is ConnectionException) throw classified;
    }
  }

  @override
  Future<List<ActivityModel>> getClubActivities(
    int clubId, {
    int? clubTypeId,
    int? seriesId,
    CancelToken? cancelToken,
  }) async {
    try {
      // The API defaults to 20 rows, newest created first. The calendar needs
      // every active activity, including dates before that first page.
      const pageSize = 100;
      final all = <ActivityModel>[];
      var page = 1;

      while (page <= 20) {
        final queryParams = <String, dynamic>{
          'active': 'true',
          'page': page,
          'limit': pageSize,
        };
        if (clubTypeId != null) queryParams['clubTypeId'] = clubTypeId;
        if (seriesId != null) queryParams['seriesId'] = seriesId;

        final response = await _dio.get(
          '$_baseUrl${ApiEndpoints.clubs}/$clubId/activities',
          queryParameters: queryParams,
          cancelToken: cancelToken,
        );

        if (response.statusCode != 200 && response.statusCode != 201) {
          throw ServerException(
            message: tr('activities.errors.fetch_list'),
            code: response.statusCode,
          );
        }

        final responseBody = response.data as Map<String, dynamic>;
        final data = responseBody['data'] as List<dynamic>;
        all.addAll(
          data.map(
            (json) => ActivityModel.fromJson(json as Map<String, dynamic>),
          ),
        );

        final meta = responseBody['meta'];
        final hasNext = meta is Map && meta['hasNextPage'] == true;
        if (!hasNext || data.isEmpty) break;
        page++;
      }

      return all;
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en getClubActivities', tag: _tag, error: e);
      if (e is DioException) {
        throw ServerException(
            message: e.message ?? tr('common.error_network'),
            code: e.response?.statusCode);
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<ActivityModel> getActivityById(
    int activityId, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        '$_baseUrl${ApiEndpoints.activities}/$activityId',
        cancelToken: cancelToken,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return ActivityModel.fromJson(response.data as Map<String, dynamic>);
      }

      throw ServerException(
          message: tr('activities.errors.fetch_one'),
          code: response.statusCode);
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en getActivityById', tag: _tag, error: e);
      if (e is DioException) {
        throw ServerException(
            message: e.message ?? tr('common.error_network'),
            code: e.response?.statusCode);
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<List<AttendanceModel>> getActivityAttendance(
    int activityId, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        '$_baseUrl${ApiEndpoints.activities}/$activityId/attendance',
        cancelToken: cancelToken,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final List<dynamic> data = response.data as List<dynamic>;
        return data
            .map((json) =>
                AttendanceModel.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw ServerException(
          message: tr('activities.errors.fetch_attendance'),
          code: response.statusCode);
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en getActivityAttendance', tag: _tag, error: e);
      if (e is DioException) {
        throw ServerException(
            message: e.message ?? tr('common.error_network'),
            code: e.response?.statusCode);
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<ActivityModel> createActivity({
    required int clubId,
    required CreateActivityRequest request,
  }) async {
    try {
      AppLogger.i('Creando actividad: ${request.name}', tag: _tag);

      final response = await _dio.post(
        '$_baseUrl${ApiEndpoints.clubs}/$clubId/activities',
        data: request.toJson(),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final responseData = response.data;
        // El backend puede devolver { data: {...} } o directamente el objeto
        final activityData = responseData is Map<String, dynamic> &&
                responseData.containsKey('data')
            ? responseData['data'] as Map<String, dynamic>
            : responseData as Map<String, dynamic>;
        return ActivityModel.fromJson(activityData);
      }

      throw ServerException(
          message: tr('activities.errors.create'), code: response.statusCode);
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en createActivity', tag: _tag, error: e);
      if (e is DioException) {
        final message = e.response?.data is Map
            ? (e.response!.data['message'] ??
                e.message ??
                tr('common.error_network'))
            : (e.message ?? tr('common.error_network'));
        throw ServerException(
          message: message.toString(),
          code: e.response?.statusCode,
        );
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<ActivityModel> updateActivity({
    required int activityId,
    String? name,
    String? description,
    double? lat,
    double? long,
    String? activityTime,
    String? activityDate,
    String? activityEndDate,
    String? activityPlace,
    int? platform,
    int? activityTypeId,
    String? linkMeet,
    bool? active,
    Set<String> clearFields = const {},
    List<int>? clubSectionIds,
    String? image,
    String? audience,
    List<int>? classes,
  }) async {
    try {
      AppLogger.i('Actualizando actividad: $activityId', tag: _tag);

      final data = <String, dynamic>{};
      if (name != null) data['name'] = name;
      if (description != null) data['description'] = description;
      if (lat != null) data['lat'] = lat;
      if (long != null) data['long'] = long;
      if (activityTime != null) data['activity_time'] = activityTime;
      if (activityDate != null) data['activity_date'] = activityDate;
      if (activityEndDate != null) data['activity_end_date'] = activityEndDate;
      if (activityPlace != null) data['activity_place'] = activityPlace;
      if (platform != null) data['platform'] = platform;
      if (activityTypeId != null) data['activity_type_id'] = activityTypeId;
      if (linkMeet != null) data['link_meet'] = linkMeet;
      if (active != null) data['active'] = active;
      if (image != null) data['image'] = image;
      if (audience != null) {
        data['audience'] = audience;
        if (audience == 'classes') data['classes'] = classes ?? const <int>[];
      }

      // Campos explícitamente nulos (el backend usa undefined-check, necesitamos la clave presente)
      for (final field in clearFields) {
        data[field] = null;
      }

      // Joint activity sections — sent when provided (2+ IDs).
      // TODO(backend): stripped by NestJS whitelist until UpdateActivityDto adds club_section_ids.
      if (clubSectionIds != null && clubSectionIds.length >= 2) {
        data['club_section_ids'] = clubSectionIds;
      }

      final response = await _dio.patch(
        '$_baseUrl${ApiEndpoints.activities}/$activityId',
        data: data,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final activityData = response.data['activity'] ?? response.data;
        return ActivityModel.fromJson(activityData as Map<String, dynamic>);
      }

      throw ServerException(
          message: tr('activities.errors.update'), code: response.statusCode);
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en updateActivity', tag: _tag, error: e);
      if (e is DioException) {
        throw ServerException(
          message: e.response?.data?['message'] ??
              e.message ??
              tr('common.error_network'),
          code: e.response?.statusCode,
        );
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<void> deleteActivity(int activityId) async {
    try {
      AppLogger.i('Eliminando actividad: $activityId', tag: _tag);

      final response = await _dio.delete(
        '$_baseUrl${ApiEndpoints.activities}/$activityId',
      );

      if (response.statusCode == 200 || response.statusCode == 201) return;

      throw ServerException(
          message: tr('activities.errors.delete'), code: response.statusCode);
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en deleteActivity', tag: _tag, error: e);
      if (e is DioException) {
        throw ServerException(
          message: e.response?.data?['message'] ??
              e.message ??
              tr('common.error_network'),
          code: e.response?.statusCode,
        );
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<int> registerAttendance(int activityId, List<String> userIds) async {
    try {
      AppLogger.i('Registrando asistencia: ${userIds.length} usuarios',
          tag: _tag);

      final response = await _dio.post(
        '$_baseUrl${ApiEndpoints.activities}/$activityId/attendance',
        data: {'user_ids': userIds},
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final recordedCount =
            response.data['recorded_count'] as int? ?? userIds.length;
        AppLogger.i('Asistencia registrada: $recordedCount usuarios',
            tag: _tag);
        return recordedCount;
      }

      throw ServerException(
          message: tr('activities.errors.register_attendance'),
          code: response.statusCode);
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en registerAttendance', tag: _tag, error: e);
      if (e is DioException) {
        // Validation errors come back with `message` as a list of strings.
        final raw =
            e.response?.data is Map ? e.response?.data['message'] : null;
        final message = raw is List
            ? raw.join('\n')
            : raw is String
                ? raw
                : null;
        throw ServerException(
          message: message ??
              (e.response == null
                  ? tr('common.error_network')
                  : tr('activities.errors.register_attendance')),
          code: e.response?.statusCode,
        );
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<MyActivityRsvp> getMyRsvp(int activityId) async {
    try {
      final response = await _dio.get(
        '$_baseUrl${ApiEndpoints.activities}/$activityId/rsvp',
      );
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return MyActivityRsvp.fromJson(data);
      }
      if (data is Map) {
        return MyActivityRsvp.fromJson(Map<String, dynamic>.from(data));
      }
      throw ServerException(message: tr('activities.errors.fetch_attendance'));
    } catch (e) {
      _rethrowIfOffline(e);
      _throwServerException(e, tr('activities.errors.fetch_attendance'));
    }
  }

  @override
  Future<String> setMyRsvp(int activityId, String status) async {
    try {
      final response = await _dio.put(
        '$_baseUrl${ApiEndpoints.activities}/$activityId/rsvp',
        data: {'status': status},
      );
      final data = response.data;
      if (data is Map && data['status'] is String) {
        return data['status'] as String;
      }
      return status;
    } catch (e) {
      _rethrowIfOffline(e);
      _throwServerException(e, tr('activities.errors.register_attendance'));
    }
  }

  @override
  Future<List<AttendanceRosterMember>> getAttendanceRoster(
    int activityId,
  ) async {
    try {
      final response = await _dio.get(
        '$_baseUrl${ApiEndpoints.activities}/$activityId/attendance-roster',
      );
      final data = response.data;
      final rawMembers = data is Map ? data['members'] : null;
      if (rawMembers is! List) return const [];
      return rawMembers
          .whereType<Map>()
          .map(
            (row) => AttendanceRosterMember.fromJson(
              Map<String, dynamic>.from(row),
            ),
          )
          .toList();
    } catch (e) {
      _rethrowIfOffline(e);
      _throwServerException(e, tr('activities.errors.fetch_attendance'));
    }
  }

  Never _throwServerException(Object error, String fallback) {
    if (error is DioException) {
      final body = error.response?.data;
      final message = body is Map && body['message'] is String
          ? body['message'] as String
          : error.message ?? fallback;
      throw ServerException(message: message, code: error.response?.statusCode);
    }
    if (error is ServerException || error is AuthException) throw error;
    throw ServerException(message: error.toString());
  }

  @override
  Future<String> uploadActivityImage(int activityId, File imageFile) async {
    try {
      AppLogger.i('Subiendo imagen para actividad: $activityId', tag: _tag);

      final fileName = imageFile.path.split('/').last;
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          imageFile.path,
          filename: fileName,
        ),
      });

      final response = await _dio.post(
        '$_baseUrl${ApiEndpoints.activities}/$activityId/image',
        data: formData,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final responseData = response.data as Map<String, dynamic>;
        final data = responseData['data'] as Map<String, dynamic>;
        final url = data['url'] as String;
        AppLogger.i('Imagen subida exitosamente para actividad: $activityId',
            tag: _tag);
        return url;
      }

      throw ServerException(
        message: tr('activities.errors.upload_image'),
        code: response.statusCode,
      );
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en uploadActivityImage', tag: _tag, error: e);
      if (e is DioException) {
        final message = e.response?.data is Map
            ? (e.response!.data['message'] ??
                e.message ??
                tr('common.error_network'))
            : (e.message ?? tr('common.error_network'));
        throw ServerException(
          message: message.toString(),
          code: e.response?.statusCode,
        );
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<List<ClubSectionModel>> getClubSections(
    int clubId, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        '$_baseUrl${ApiEndpoints.clubs}/$clubId/sections',
        cancelToken: cancelToken,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final List<dynamic> data = response.data as List<dynamic>;
        return data
            .map((json) =>
                ClubSectionModel.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw ServerException(
        message: tr('activities.errors.fetch_club_sections'),
        code: response.statusCode,
      );
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en getClubSections', tag: _tag, error: e);
      if (e is DioException) {
        throw ServerException(
          message: e.response?.data?['message'] ??
              e.message ??
              tr('common.error_network'),
          code: e.response?.statusCode,
        );
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  Map<String, dynamic> _unwrapObject(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final nested = raw['data'];
      if (nested is Map<String, dynamic>) return nested;
      return raw;
    }
    throw ServerException(message: tr('common.error_network'));
  }

  ServerException _fromDio(DioException e, String fallback) {
    final message = e.response?.data is Map
        ? (e.response!.data['message'] ?? e.message ?? fallback)
        : (e.message ?? fallback);
    return ServerException(
      message: message.toString(),
      code: e.response?.statusCode,
    );
  }

  @override
  Future<ActivitySeriesPreview> previewActivitySeries({
    required int clubId,
    required CreateActivityRequest request,
  }) async {
    try {
      final response = await _dio.post(
        '$_baseUrl${ApiEndpoints.clubs}/$clubId/activity-series/preview',
        data: request.toJson(),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final body = _unwrapObject(response.data);
        final dates = (body['dates'] as List<dynamic>? ?? [])
            .map((e) => e.toString().split('T').first)
            .toList();
        return ActivitySeriesPreview(
          count: (body['count'] as num?)?.toInt() ?? dates.length,
          dates: dates,
          until: (body['until'] ?? '').toString().split('T').first,
        );
      }
      throw ServerException(
        message: tr('activities.errors.create'),
        code: response.statusCode,
      );
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en previewActivitySeries', tag: _tag, error: e);
      if (e is DioException) {
        throw _fromDio(e, tr('common.error_network'));
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<CreateActivitySeriesResult> createActivitySeries({
    required int clubId,
    required CreateActivityRequest request,
  }) async {
    try {
      final response = await _dio.post(
        '$_baseUrl${ApiEndpoints.clubs}/$clubId/activity-series',
        data: request.toJson(),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final body = _unwrapObject(response.data);
        final series = body['series'];
        final seriesMap = series is Map<String, dynamic> ? series : body;
        final ids = (body['activity_ids'] as List<dynamic>? ?? [])
            .map((e) => (e as num).toInt())
            .toList();
        return CreateActivitySeriesResult(
          seriesId: (seriesMap['activity_series_id'] as num?)?.toInt() ?? 0,
          createdCount: (body['created_count'] as num?)?.toInt() ?? ids.length,
          activityIds: ids,
        );
      }
      throw ServerException(
        message: tr('activities.errors.create'),
        code: response.statusCode,
      );
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en createActivitySeries', tag: _tag, error: e);
      if (e is DioException) {
        throw _fromDio(e, tr('common.error_network'));
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<ActivitySeriesSummary> getActivitySeries(int seriesId) async {
    try {
      final response = await _dio.get(
        '$_baseUrl${ApiEndpoints.activitiesSeries}/$seriesId',
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final body = _unwrapObject(response.data);
        final countsRaw = body['counts'];
        ActivitySeriesCounts? counts;
        if (countsRaw is Map<String, dynamic>) {
          counts = ActivitySeriesCounts(
            total: (countsRaw['total'] as num?)?.toInt() ?? 0,
            active: (countsRaw['active'] as num?)?.toInt() ?? 0,
            upcoming: (countsRaw['upcoming'] as num?)?.toInt() ?? 0,
            past: (countsRaw['past'] as num?)?.toInt() ?? 0,
          );
        }
        return ActivitySeriesSummary(
          id: (body['activity_series_id'] as num?)?.toInt() ?? seriesId,
          name: (body['name'] as String?) ?? '',
          kind: (body['kind'] as String?) ?? '',
          intervalDays: (body['interval_days'] as num?)?.toInt(),
          weekdays: (body['weekdays'] as List<dynamic>? ?? [])
              .map((e) => (e as num).toInt())
              .toList(),
          firstDate: (body['first_date'] ?? '').toString().split('T').first,
          untilDate: (body['until_date'] ?? '').toString().split('T').first,
          counts: counts,
        );
      }
      throw ServerException(
        message: tr('activities.errors.fetch_one'),
        code: response.statusCode,
      );
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en getActivitySeries', tag: _tag, error: e);
      if (e is DioException) {
        throw _fromDio(e, tr('common.error_network'));
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<int> cancelFutureActivitySeries(int seriesId) async {
    try {
      final response = await _dio.post(
        '$_baseUrl${ApiEndpoints.activitiesSeries}/$seriesId/cancel-future',
        data: const {},
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final body = _unwrapObject(response.data);
        return (body['canceled_count'] as num?)?.toInt() ?? 0;
      }
      throw ServerException(
        message: tr('activities.errors.delete'),
        code: response.statusCode,
      );
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en cancelFutureActivitySeries', tag: _tag, error: e);
      if (e is DioException) {
        throw _fromDio(e, tr('common.error_network'));
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }

  @override
  Future<int> extendActivitySeries({
    required int seriesId,
    required String until,
  }) async {
    try {
      final response = await _dio.post(
        '$_baseUrl${ApiEndpoints.activitiesSeries}/$seriesId/extend',
        data: {'until': until},
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final body = _unwrapObject(response.data);
        return (body['created_count'] as num?)?.toInt() ?? 0;
      }
      throw ServerException(
        message: tr('activities.errors.create'),
        code: response.statusCode,
      );
    } catch (e) {
      _rethrowIfOffline(e);
      AppLogger.e('Error en extendActivitySeries', tag: _tag, error: e);
      if (e is DioException) {
        throw _fromDio(e, tr('common.error_network'));
      }
      if (e is ServerException || e is AuthException) rethrow;
      throw ServerException(message: e.toString());
    }
  }
}
