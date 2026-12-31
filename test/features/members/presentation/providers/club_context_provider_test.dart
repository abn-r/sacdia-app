import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';

import '../../../../support/riverpod_test_support.dart';

/// Auth whose state the test drives, like `AuthNotifier` does on logout and
/// login: `AsyncLoading` first, then the new session.
class _ControlledAuth extends AuthNotifier {
  _ControlledAuth(this._initial);

  final UserEntity? _initial;

  @override
  Future<UserEntity?> build() async => _initial;

  void emit(AsyncValue<UserEntity?> value) => state = value;
}

UserEntity _adult(String id, {required int clubId, required int sectionId}) =>
    UserEntity(
      id: id,
      email: '$id@example.com',
      authorization: AuthorizationSnapshot(
        activeAssignmentId: 'a-$id',
        clubAssignments: [
          AuthorizationGrant(
            assignmentId: 'a-$id',
            roleName: 'director',
            clubId: clubId,
            sectionId: sectionId,
          ),
        ],
      ),
    );

/// A session without an active club (a linked phone, a teen without a club).
const _noClub = UserEntity(id: 'no-club', email: 'no-club@example.com');

/// Lets the `selectAsync` notifications and rebuilds settle.
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late ProviderContainer container;
  late _ControlledAuth auth;

  setUp(() {
    auth = _ControlledAuth(_adult('director', clubId: 1, sectionId: 10));
    container = createTestContainer(
      overrides: [authNotifierProvider.overrideWith(() => auth)],
    );
  });

  /// The director's screens watch the club context, then the user logs out:
  /// the screens unmount, auth goes through loading to null, and the profile
  /// purge invalidates the context like `purgeProfileScopeProviders` does.
  Future<void> directorSessionThenLogout() async {
    final screen = container.listen(clubContextProvider, (_, __) {});
    expect((await container.read(clubContextProvider.future))?.clubId, 1);

    screen.close();
    auth.emit(const AsyncLoading());
    auth.emit(const AsyncData(null));
    await _settle();
    container.invalidate(clubContextProvider);
  }

  group('clubContextProvider after a logout in the same process', () {
    test('the next adult never reads the previous club', () async {
      await directorSessionThenLogout();

      auth.emit(AsyncData(_adult('other', clubId: 2, sectionId: 20)));

      // A screen of the new session reads `.value` on its first frame.
      final first = container.read(clubContextProvider);
      expect(first.value?.clubId, isNot(1));
      expect((await container.read(clubContextProvider.future))?.clubId, 2);
    });

    test('a session without a club never reads the previous club', () async {
      await directorSessionThenLogout();

      auth.emit(const AsyncData(_noClub));

      final first = container.read(clubContextProvider);
      expect(first.value, isNull);
      expect(await container.read(clubContextProvider.future), isNull);
    });

    test('a screen kept mounted through the logout never sees the old club',
        () async {
      final seen = <AsyncValue<ClubContext?>>[];
      final screen = container.listen(
        clubContextProvider,
        (_, next) => seen.add(next),
      );
      addTearDown(screen.close);
      expect((await container.read(clubContextProvider.future))?.clubId, 1);
      seen.clear();

      auth.emit(const AsyncLoading());
      auth.emit(const AsyncData(null));
      await _settle();

      expect(seen, isNotEmpty);
      expect(seen.map((v) => v.value?.clubId), everyElement(isNull));
      expect(screen.read().value, isNull);
    });
  });

  test('switching the active grant rebuilds the context', () async {
    final screen = container.listen(clubContextProvider, (_, __) {});
    addTearDown(screen.close);
    expect((await container.read(clubContextProvider.future))?.clubId, 1);

    auth.emit(AsyncData(_adult('director', clubId: 3, sectionId: 30)));
    await _settle();
    expect(screen.read().value?.clubId, 3);
    expect((await container.read(clubContextProvider.future))?.clubId, 3);
  });
}
