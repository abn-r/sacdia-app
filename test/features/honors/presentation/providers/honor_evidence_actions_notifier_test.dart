import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/features/honors/domain/entities/user_honor.dart';
import 'package:sacdia_app/features/honors/domain/repositories/honors_repository.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';

import '../../../../support/riverpod_test_support.dart';

final _honor = UserHonor(
  id: 77,
  honorId: 7,
  userId: 'user-1',
  images: const ['a.jpg', 'b.jpg'],
  validationStatus: 'IN_PROGRESS',
  date: DateTime(2026, 6, 11),
);

/// Answers late, like the network, so an unwatched provider can be disposed.
class _SlowRepository implements HonorsRepository {
  int calls = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    if (invocation.memberName == #uploadHonorFile) return _upload();
    if (invocation.memberName == #updateUserHonor) return _update();
    throw UnimplementedError(invocation.memberName.toString());
  }

  Future<Either<Failure, void>> _upload() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return const Right(null);
  }

  Future<Either<Failure, UserHonor>> _update() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return Right(_honor);
  }
}

void main() {
  // The evidence screen only `ref.read`s the notifier: nobody listens to it.
  test('an upload nobody watches still reports success', () async {
    final repository = _SlowRepository();
    final container = createTestContainer(
      overrides: [honorsRepositoryProvider.overrideWithValue(repository)],
    );

    final success = await container
        .read(honorEvidenceActionsNotifierProvider.notifier)
        .uploadFile(
          userId: 'user-1',
          honorId: 7,
          file: File('evidence.jpg'),
          fileName: 'evidence.jpg',
          skipInvalidation: true,
        );

    expect(success, isTrue);
    expect(repository.calls, 1);
  });

  test('a delete nobody watches still reports success', () async {
    final repository = _SlowRepository();
    final container = createTestContainer(
      overrides: [honorsRepositoryProvider.overrideWithValue(repository)],
    );

    final success = await container
        .read(honorEvidenceActionsNotifierProvider.notifier)
        .deleteEvidenceFile(
          userId: 'user-1',
          userHonor: _honor,
          imageUrl: 'a.jpg',
        );

    expect(success, isTrue);
  });
}
