import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/auth/presentation/providers/login_notice_provider.dart';

import 'auth_notifier_test_support.dart';

const _user = UserEntity(
  id: 'u-1',
  email: 'ana@example.com',
  name: 'Ana',
  postRegisterComplete: true,
);

class _Repo extends FakeAuthRepository {
  _Repo(this.result);

  Either<Failure, void> result;
  bool signedIn = true;
  int updateCalls = 0;
  int getCurrentUserCalls = 0;
  int signOutCalls = 0;

  @override
  Future<bool> hasLocalToken() async => signedIn;

  @override
  Future<Either<Failure, UserEntity?>> getCurrentUser() async {
    getCurrentUserCalls++;
    return signedIn ? const Right(_user) : const Right(null);
  }

  @override
  Future<Either<Failure, void>> updatePassword(
    String currentPassword,
    String newPassword,
  ) async {
    updateCalls++;
    return result;
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    signOutCalls++;
    signedIn = false;
    return const Right(null);
  }
}

void main() {
  test(
      'success signs out on purpose and leaves the password-changed notice '
      '(no /auth/me with the revoked token)', () async {
    final repo = _Repo(const Right(null));
    final container = await buildAuthContainer(repo: repo);
    await container.read(authNotifierProvider.future);
    final meCallsBefore = repo.getCurrentUserCalls;

    final error = await container
        .read(authNotifierProvider.notifier)
        .updatePassword(currentPassword: 'old', newPassword: 'New-pass-12345');

    expect(error, isNull);
    expect(repo.signOutCalls, 1);
    expect(repo.getCurrentUserCalls, meCallsBefore);
    expect(container.read(authNotifierProvider).value, isNull);
    expect(
      container.read(loginNoticeProvider),
      LoginNotice.passwordChanged,
    );
  });

  test('failure keeps the session, returns the message and sets no notice',
      () async {
    final repo = _Repo(const Left(
      AuthFailure(
        message: 'fallback text',
        code: 400,
        errorCode: 'AUTH_INVALID_PASSWORD',
      ),
    ));
    final container = await buildAuthContainer(repo: repo);
    await container.read(authNotifierProvider.future);

    final error = await container
        .read(authNotifierProvider.notifier)
        .updatePassword(currentPassword: 'bad', newPassword: 'New-pass-12345');

    // Without a loaded catalog `errors.auth_invalid_password` resolves to the
    // key itself, so the data-layer message is used; the key's presence in the
    // four languages is covered by translation_parity_test.
    expect(error, 'fallback text');
    expect(repo.signOutCalls, 0);
    expect(container.read(authNotifierProvider).value?.id, 'u-1');
    expect(container.read(loginNoticeProvider), isNull);
  });
}
