import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/network/network_info.dart';
import 'package:sacdia_app/features/activities/data/datasources/activities_remote_data_source.dart';
import 'package:sacdia_app/features/activities/data/repositories/activities_repository_impl.dart';
import 'package:sacdia_app/features/activities/domain/entities/create_activity_request.dart';

/// Every call fails as if the server could not be reached.
class _OfflineDataSource implements ActivitiesRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<Never>.error(ConnectionException(message: 'unreachable'));
}

class _Online implements NetworkInfo {
  @override
  Future<bool> get isConnected async => true;
}

void main() {
  final repository = ActivitiesRepositoryImpl(
    remoteDataSource: _OfflineDataSource(),
    networkInfo: _Online(),
  );

  test('loading an activity offline is a connection failure', () async {
    final result = await repository.getActivityById(7);

    expect(result.fold((f) => f, (_) => null), isA<ConnectionFailure>());
  });

  test('creating an activity offline is a connection failure', () async {
    final result = await repository.createActivity(
      clubId: 1,
      request: const CreateActivityRequest(
        name: 'Reunión',
        lat: 0,
        long: 0,
        activityPlace: 'Virtual',
        clubSectionId: 2,
      ),
    );

    expect(result.fold((f) => f, (_) => null), isA<ConnectionFailure>());
  });
}
