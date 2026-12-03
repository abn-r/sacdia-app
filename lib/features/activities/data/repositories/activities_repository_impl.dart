import 'dart:io';

import 'package:dartz/dartz.dart';
import '../../../../core/errors/exceptions.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/network/network_info.dart';
import '../../../../core/usecases/cancellation_token.dart';
import '../../../../core/network/cancel_token_adapter.dart';
import '../../domain/entities/activity.dart';
import '../../domain/entities/activity_club_section.dart';
import '../../domain/entities/activity_rsvp.dart';
import '../../domain/entities/attendance.dart';
import '../../domain/repositories/activities_repository.dart';
import '../datasources/activities_remote_data_source.dart';
import '../../domain/entities/create_activity_request.dart';
import '../../domain/entities/activity_series.dart';

/// Implementación del repositorio de actividades
class ActivitiesRepositoryImpl implements ActivitiesRepository {
  final ActivitiesRemoteDataSource remoteDataSource;
  final NetworkInfo networkInfo;

  ActivitiesRepositoryImpl({
    required this.remoteDataSource,
    required this.networkInfo,
  });

  @override
  Future<Either<Failure, List<Activity>>> getClubActivities(
    int clubId, {
    int? clubTypeId,
    int? seriesId,
    RequestCancelToken? cancelToken,
  }) async {
    try {
      final activityModels = await remoteDataSource.getClubActivities(
        clubId,
        clubTypeId: clubTypeId,
        seriesId: seriesId,
        cancelToken: cancelToken.asDioCancelToken(),
      );
      final activities =
          activityModels.map((model) => model.toEntity()).toList();
      return Right(activities);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, Activity>> getActivityById(
    int activityId, {
    RequestCancelToken? cancelToken,
  }) async {
    try {
      final activityModel = await remoteDataSource.getActivityById(
        activityId,
        cancelToken: cancelToken.asDioCancelToken(),
      );
      return Right(activityModel.toEntity());
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<Attendance>>> getActivityAttendance(
    int activityId, {
    RequestCancelToken? cancelToken,
  }) async {
    try {
      final attendanceModels = await remoteDataSource.getActivityAttendance(
        activityId,
        cancelToken: cancelToken.asDioCancelToken(),
      );
      final attendances =
          attendanceModels.map((model) => model.toEntity()).toList();
      return Right(attendances);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<ActivityClubSection>>> getClubSections(
    int clubId, {
    RequestCancelToken? cancelToken,
  }) async {
    try {
      final sections = await remoteDataSource.getClubSections(
        clubId,
        cancelToken: cancelToken.asDioCancelToken(),
      );
      return Right(sections);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, Activity>> createActivity({
    required int clubId,
    required CreateActivityRequest request,
  }) async {
    try {
      final activityModel = await remoteDataSource.createActivity(
        clubId: clubId,
        request: request,
      );
      return Right(activityModel.toEntity());
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, Activity>> updateActivity({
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
      final activityModel = await remoteDataSource.updateActivity(
        activityId: activityId,
        name: name,
        description: description,
        lat: lat,
        long: long,
        activityTime: activityTime,
        activityDate: activityDate,
        activityEndDate: activityEndDate,
        activityPlace: activityPlace,
        platform: platform,
        activityTypeId: activityTypeId,
        linkMeet: linkMeet,
        active: active,
        clearFields: clearFields,
        clubSectionIds: clubSectionIds,
        image: image,
        audience: audience,
        classes: classes,
      );
      return Right(activityModel.toEntity());
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> deleteActivity(int activityId) async {
    try {
      await remoteDataSource.deleteActivity(activityId);
      return const Right(null);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> registerAttendance(
    int activityId,
    List<String> userIds,
  ) async {
    try {
      final recordedCount = await remoteDataSource.registerAttendance(
        activityId,
        userIds,
      );
      return Right(recordedCount);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, String>> uploadActivityImage(
    int activityId,
    File imageFile,
  ) async {
    try {
      final url =
          await remoteDataSource.uploadActivityImage(activityId, imageFile);
      return Right(url);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, ActivitySeriesPreview>> previewActivitySeries({
    required int clubId,
    required CreateActivityRequest request,
  }) async {
    try {
      return Right(
        await remoteDataSource.previewActivitySeries(
          clubId: clubId,
          request: request,
        ),
      );
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, CreateActivitySeriesResult>> createActivitySeries({
    required int clubId,
    required CreateActivityRequest request,
  }) async {
    try {
      return Right(
        await remoteDataSource.createActivitySeries(
          clubId: clubId,
          request: request,
        ),
      );
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, ActivitySeriesSummary>> getActivitySeries(
    int seriesId,
  ) async {
    try {
      return Right(await remoteDataSource.getActivitySeries(seriesId));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> cancelFutureActivitySeries(int seriesId) async {
    try {
      return Right(await remoteDataSource.cancelFutureActivitySeries(seriesId));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, MyActivityRsvp>> getMyRsvp(int activityId) async {
    try {
      return Right(await remoteDataSource.getMyRsvp(activityId));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, String>> setMyRsvp(
    int activityId,
    String status,
  ) async {
    try {
      return Right(await remoteDataSource.setMyRsvp(activityId, status));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<AttendanceRosterMember>>> getAttendanceRoster(
    int activityId,
  ) async {
    try {
      return Right(await remoteDataSource.getAttendanceRoster(activityId));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> extendActivitySeries({
    required int seriesId,
    required String until,
  }) async {
    try {
      return Right(
        await remoteDataSource.extendActivitySeries(
          seriesId: seriesId,
          until: until,
        ),
      );
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } on ConnectionException catch (e) {
      return Left(ConnectionFailure(message: e.message));
    } on AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(UnexpectedFailure(message: e.toString()));
    }
  }
}
