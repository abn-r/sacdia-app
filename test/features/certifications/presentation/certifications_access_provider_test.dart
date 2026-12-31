import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/usecases/cancellation_token.dart';
import 'package:sacdia_app/features/auth/domain/entities/acting_for_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/certifications/domain/entities/certification.dart';
import 'package:sacdia_app/features/certifications/domain/entities/certification_eligibility.dart';
import 'package:sacdia_app/features/certifications/domain/entities/certification_status.dart';
import 'package:sacdia_app/features/certifications/domain/entities/user_certification.dart';
import 'package:sacdia_app/features/certifications/presentation/providers/certifications_providers.dart';

import '../../../support/l10n_test_support.dart';
import '../../../support/riverpod_test_support.dart';
import 'certification_test_support.dart';

const _published = Certification(
  certificationId: 7,
  name: 'Instructor',
  active: true,
  modulesCount: 8,
);

const _other = Certification(
  certificationId: 8,
  name: 'Director',
  active: true,
  modulesCount: 5,
);

const _draft = Certification(
  certificationId: 9,
  name: 'Sin publicar',
  active: false,
  modulesCount: 1,
);

Right<Failure, CertificationEligibility> _eligible(bool value) =>
    Right(CertificationEligibility(eligible: value));

Future<bool> _access(FakeCertificationsRepository repo) async {
  final container = createTestContainer(overrides: [
    authNotifierProvider.overrideWith(FakeCertificationAuth.new),
    certificationsRepositoryProvider.overrideWithValue(repo),
  ]);
  return container.read(certificationsAccessProvider.future);
}

/// Counts every call, to prove that a restricted session asks nothing.
class _CountingRepository extends FakeCertificationsRepository {
  int calls = 0;

  @override
  Future<Either<Failure, List<Certification>>> getCertifications({
    RequestCancelToken? cancelToken,
  }) {
    calls++;
    return super.getCertifications(cancelToken: cancelToken);
  }

  @override
  Future<Either<Failure, List<UserCertification>>> getUserCertifications(
    String userId, {
    RequestCancelToken? cancelToken,
  }) {
    calls++;
    return super.getUserCertifications(userId, cancelToken: cancelToken);
  }

  @override
  Future<Either<Failure, CertificationEligibility>> getEligibility(
    String userId,
    int certificationId, {
    RequestCancelToken? cancelToken,
  }) {
    calls++;
    return super.getEligibility(
      userId,
      certificationId,
      cancelToken: cancelToken,
    );
  }
}

class _SessionAuth extends AuthNotifier {
  _SessionAuth(this._user);

  final UserEntity _user;

  @override
  Future<UserEntity?> build() async => _user;

  void become(UserEntity user) => state = AsyncData(user);
}

UserEntity _session(PrincipalKind kind, {SupervisionStatus? supervision}) =>
    UserEntity(
      id: 'user-1',
      principal: PrincipalInfo(
        kind: kind,
        supervision:
            supervision == null ? null : SupervisionInfo(status: supervision),
      ),
    );

/// Sessions the server answers with 403 on every `users/:id/certifications`.
final _restrictedSessions = <String, UserEntity>{
  'a teen with a verified guardian': _session(
    PrincipalKind.supervisedUser,
    supervision: SupervisionStatus.active,
  ),
  'a teen without a guardian': _session(
    PrincipalKind.supervisedUser,
    supervision: SupervisionStatus.pendingGuardian,
  ),
  'a linked device': _session(PrincipalKind.linkedDevice),
  'an account without birth date': _session(PrincipalKind.ageUnknownUser),
  'a released adult': _session(PrincipalKind.releasedUser),
  'an unknown principal': _session(PrincipalKind.unknown),
  'a guardian acting for a minor': _session(PrincipalKind.guardianActing),
  'a session acting for a minor': const UserEntity(
    id: 'user-1',
    actingFor: ActingForInfo(actorUserId: 'g-1', dependentUserId: 'user-1'),
  ),
};

/// Who sees certifications in Mis clases, Explorar and the profile: someone
/// already enrolled, or eligible for at least one published certification.
void main() {
  setUpAll(loadSpanishTranslations);

  test('an active enrollment is enough, without asking eligibility', () async {
    final repo = FakeCertificationsRepository()
      ..catalog = [_published]
      ..enrollments = [sampleEnrollment()];

    expect(await _access(repo), isTrue);
  });

  test('a withdrawn enrollment does not count', () async {
    final repo = FakeCertificationsRepository()
      ..catalog = [_published]
      ..enrollments = [
        sampleEnrollment(status: CertificationEnrollmentStatus.withdrawn),
      ]
      ..eligibility = {7: _eligible(false)};

    expect(await _access(repo), isFalse);
  });

  test('eligible for any published certification', () async {
    final repo = FakeCertificationsRepository()
      ..catalog = [_published, _other]
      ..eligibility = {7: _eligible(false), 8: _eligible(true)};

    expect(await _access(repo), isTrue);
  });

  test('unpublished certifications are never asked about', () async {
    final repo = FakeCertificationsRepository()
      ..catalog = [_draft]
      ..eligibility = {9: _eligible(true)};

    expect(await _access(repo), isFalse);
  });

  test('not eligible for any and not enrolled: hidden', () async {
    final repo = FakeCertificationsRepository()
      ..catalog = [_published, _other]
      ..eligibility = {7: _eligible(false), 8: _eligible(false)};

    expect(await _access(repo), isFalse);
  });

  test('a failed check is not remembered as «no»', () async {
    final repo = FakeCertificationsRepository()
      ..catalog = [_published, _other]
      ..eligibility = {
        7: _eligible(false),
        8: const Left(ServerFailure(message: 'offline')),
      };

    await expectLater(_access(repo), throwsA(anything));
  });

  test('one eligible certification wins over a failed check', () async {
    final repo = FakeCertificationsRepository()
      ..catalog = [_published, _other]
      ..eligibility = {
        7: const Left(ServerFailure(message: 'offline')),
        8: _eligible(true),
      };

    expect(await _access(repo), isTrue);
  });

  group('sessions the server rejects ask nothing', () {
    _restrictedSessions.forEach((name, user) {
      test(name, () async {
        final repo = _CountingRepository()
          ..catalog = [_published]
          ..enrollments = [sampleEnrollment()]
          ..eligibility = {7: _eligible(true)};
        final container = createTestContainer(overrides: [
          authNotifierProvider.overrideWith(() => _SessionAuth(user)),
          certificationsRepositoryProvider.overrideWithValue(repo),
        ]);

        expect(
          await container.read(certificationsAccessProvider.future),
          isFalse,
        );
        expect(
          await container.read(userCertificationsProvider.future),
          isEmpty,
        );
        expect(repo.calls, 0);
      });
    });
  });

  test('a teen who becomes an adult is checked again', () async {
    final repo = _CountingRepository()
      ..catalog = [_published]
      ..eligibility = {7: _eligible(true)};
    final auth = _SessionAuth(_session(
      PrincipalKind.supervisedUser,
      supervision: SupervisionStatus.active,
    ));
    final container = createTestContainer(overrides: [
      authNotifierProvider.overrideWith(() => auth),
      certificationsRepositoryProvider.overrideWithValue(repo),
    ]);
    expect(await container.read(certificationsAccessProvider.future), isFalse);

    auth.become(_session(PrincipalKind.user));
    await container.pump();

    expect(await container.read(certificationsAccessProvider.future), isTrue);
  });
}
