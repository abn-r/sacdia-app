import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:sacdia_app/core/network/network_info.dart';
import 'package:sacdia_app/features/finances/data/datasources/finances_remote_data_source.dart';
import 'package:sacdia_app/features/finances/data/repositories/finances_repository_impl.dart';
import 'package:sacdia_app/features/finances/presentation/providers/finances_providers.dart';
import 'package:sacdia_app/features/materials/data/datasources/materials_remote_data_source.dart';
import 'package:sacdia_app/features/materials/data/repositories/materials_repository_impl.dart';
import 'package:sacdia_app/features/materials/presentation/providers/history_provider.dart';
import 'package:sacdia_app/features/materials/presentation/providers/materials_providers.dart';
import 'package:sacdia_app/features/members/data/datasources/members_remote_data_source.dart';
import 'package:sacdia_app/features/members/data/repositories/members_repository_impl.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';

import '../../support/riverpod_test_support.dart';

Never _offline() => throw ConnectionException(message: 'offline');

class _Network extends Fake implements NetworkInfo {
  @override
  Future<bool> get isConnected async => true;
}

class _Finances extends Fake implements FinancesRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => _offline();
}

class _Materials extends Fake implements MaterialsRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => _offline();
}

class _Members extends Fake implements MembersRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => _offline();
}

void main() {
  Future<void> expectOffline(Future<Object?> future) async {
    Object? error;
    try {
      await future;
    } catch (e) {
      error = e;
    }
    expect(error, isA<ConnectionFailure>());
    expect(userErrorMessage(error), 'errors.connection_error'.tr());
  }

  group('a read without connection keeps the ConnectionFailure', () {
    test('finance categories and transaction detail', () async {
      final container = createTestContainer(overrides: [
        financesRepositoryProvider.overrideWithValue(FinancesRepositoryImpl(
          remoteDataSource: _Finances(),
          networkInfo: _Network(),
        )),
      ]);
      container.listen(financeCategoriesProvider, (_, __) {});
      container.listen(transactionDetailProvider(1), (_, __) {});

      await expectOffline(container.read(financeCategoriesProvider.future));
      await expectOffline(container.read(transactionDetailProvider(1).future));
    });

    test('order history', () async {
      final container = createTestContainer(overrides: [
        materialsRepositoryProvider.overrideWithValue(MaterialsRepositoryImpl(
          remoteDataSource: _Materials(),
          networkInfo: _Network(),
        )),
      ]);
      container.listen(historyProvider, (_, __) {});

      await expectOffline(container.read(historyProvider.future));
    });

    test('member detail', () async {
      final container = createTestContainer(overrides: [
        membersRepositoryProvider.overrideWithValue(MembersRepositoryImpl(
          remoteDataSource: _Members(),
          networkInfo: _Network(),
        )),
      ]);
      container.listen(memberDetailProvider('u-1'), (_, __) {});

      await expectOffline(container.read(memberDetailProvider('u-1').future));
    });
  });

  // Wrapping a Failure in Exception(message) drops its type and errorCode, so
  // userErrorMessage can only show the generic text.
  test('providers rethrow the Failure instead of wrapping it', () {
    // Upload and delete actions whose text the staging sheet reads from the
    // Exception message.
    const actions = 'certification_requirement_providers.dart';
    final offenders = [
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart') && !f.path.endsWith(actions)))
        if (file.readAsStringSync().contains('Exception(failure.message)'))
          file.path,
    ];
    expect(offenders, isEmpty);
  });
}
