import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/router.dart';
import 'package:sacdia_app/core/constants/app_constants.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/providers/app_bootstrap_provider.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/features/auth/domain/entities/mfa.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/auth/presentation/providers/login_notice_provider.dart';
import 'package:sacdia_app/features/auth/presentation/views/login_view.dart';
import 'package:sacdia_app/features/auth/presentation/views/mfa_challenge_view.dart';
import 'package:sacdia_app/features/auth/presentation/views/restricted_account_view.dart';

import '../../../family/family_test_harness.dart';
import '../providers/auth_notifier_test_support.dart';

/// R5-06: una cuenta con verificación en dos pasos (TOTP) no podía entrar a la
/// app: el login creaba la sesión, `/auth/me` respondía 403
/// `GUARD_MFA_REQUIRED` y la app la cerraba con «no pudimos cargar tu
/// cuenta». Con el router REAL y las vistas REALES.

const _loginUser = UserEntity(id: 'u1', email: 'ana@example.com', name: 'Ana');

/// After the second step the server answers `/auth/me`. A kind the app does
/// not know lands on the static restricted screen: enough to prove the code
/// screen let go, without booting a whole club home in a widget test.
const _fullUser = UserEntity(
  id: 'u1',
  email: 'ana@example.com',
  name: 'Ana',
  postRegisterComplete: true,
  principal: PrincipalInfo(kind: PrincipalKind.unknown),
);

const _mfaRequired = AuthFailure(
  message: 'RAW SERVER TEXT',
  code: 403,
  errorCode: kMfaRequiredErrorCode,
);

class _Repo extends FakeAuthRepository {
  /// Token guardado al arrancar (sesión restringida que quedó a medias).
  bool signedIn = false;

  /// `true` mientras el token guardado es el restringido.
  bool restricted = false;
  int signOuts = 0;
  final codes = <String>[];
  Either<Failure, MfaVerifyResult> Function(String code) onVerify =
      (code) => Right(
            code == '123456'
                ? MfaVerifyResult.verified
                : MfaVerifyResult.invalidCode,
          );

  static const _latency = Duration(milliseconds: 200);

  @override
  Future<bool> hasLocalToken() async => signedIn;

  /// Latency of `/auth/me`. A cold start reads it before the test pumps any
  /// frame, where a fake-clock delay would never elapse.
  bool meLatency = true;

  @override
  Future<Either<Failure, UserEntity?>> getCurrentUser() async {
    if (meLatency) await Future<void>.delayed(_latency);
    if (!signedIn) return const Right(null);
    return restricted ? const Left(_mfaRequired) : const Right(_fullUser);
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithIdentifier({
    required String identifier,
    required String password,
  }) async {
    await Future<void>.delayed(_latency);
    signedIn = true;
    restricted = true;
    return const Right(_loginUser);
  }

  @override
  Future<Either<Failure, MfaVerifyResult>> verifyMfa(String code) async {
    await Future<void>.delayed(_latency);
    codes.add(code);
    final result = onVerify(code);
    if (result ==
        const Right<Failure, MfaVerifyResult>(
          MfaVerifyResult.verified,
        )) {
      restricted = false;
    }
    return result;
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    signOuts++;
    signedIn = false;
    restricted = false;
    return const Right(null);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<({dynamic container, dynamic router})> _start(
  WidgetTester tester,
  _Repo repo,
) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    AppConstants.welcomeCarouselSeenKey: true,
  });
  final container = await buildAuthContainer(
    repo: repo,
    prefs: await SharedPreferences.getInstance(),
  );
  addTearDown(() => container.read(routerProvider).dispose());
  container.listen(appBootstrapProvider, (_, __) {});
  await container.read(authNotifierProvider.future);
  final router = container.read(routerProvider);
  await pumpLocalizedRouterApp(tester, container, router);
  await _settle(tester);
  return (container: container, router: router);
}

Future<void> _logIn(WidgetTester tester) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), 'ana@example.com');
  await tester.enterText(fields.at(1), 'Password123');
  await tester.pump();
  tester
      .widgetList<SacButton>(find.byType(SacButton))
      .firstWhere((b) => b.variant == SacButtonVariant.primary)
      .onPressed
      ?.call();
  await _settle(tester);
}

Future<void> _typeCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextFormField), code);
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  testWidgets(
      'a login that needs the second step opens the code screen without '
      'closing the session, and a right code signs in', (tester) async {
    final repo = _Repo();
    final app = await _start(tester, repo);
    expect(find.byType(LoginView), findsOneWidget);

    await _logIn(tester);

    expect(find.byType(MfaChallengeView), findsOneWidget);
    expect(find.text('Verificación en dos pasos'), findsOneWidget);
    expect(find.textContaining('no pudimos cargar tu cuenta'), findsNothing);
    expect(find.textContaining('RAW SERVER TEXT'), findsNothing);
    expect(repo.signOuts, 0, reason: 'the restricted session is kept');
    expect(app.container.read(mfaChallengeProvider), isTrue);

    // Wrong code: inline error, field emptied, still on the screen.
    await _typeCode(tester, '000000');
    expect(repo.codes, ['000000'], reason: 'six digits submit by themselves');
    expect(
      find.text(
        'Código incorrecto. Revisa que sea el más reciente e inténtalo de '
        'nuevo.',
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller?.text,
      '',
    );
    expect(find.byType(MfaChallengeView), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
      reason: 'the field takes focus back so the next code can be typed',
    );

    // Right code: signed in, the screen and the flag are gone.
    await _typeCode(tester, '123456');
    expect(repo.codes, ['000000', '123456']);
    expect(find.byType(MfaChallengeView), findsNothing);
    expect(find.byType(LoginView), findsNothing);
    expect(find.byType(RestrictedAccountView), findsOneWidget);
    expect(app.container.read(authNotifierProvider).value?.id, 'u1');
    expect(app.container.read(mfaChallengeProvider), isFalse);
    expect(repo.signOuts, 0);
  });

  testWidgets('the code field only takes digits, at most six', (tester) async {
    final repo = _Repo()
      ..onVerify = (_) => const Right(MfaVerifyResult.invalidCode);
    await _start(tester, repo);
    await _logIn(tester);

    await tester.enterText(find.byType(TextFormField), '12a4');
    await tester.pump();
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller?.text,
      '124',
    );
    expect(repo.codes, isEmpty, reason: 'nothing is sent before six digits');
  });

  testWidgets('«Usar otra cuenta» closes the restricted session',
      (tester) async {
    final repo = _Repo();
    final app = await _start(tester, repo);
    await _logIn(tester);
    expect(find.byType(MfaChallengeView), findsOneWidget);

    await tester.tap(find.text('Usar otra cuenta'));
    await _settle(tester);

    expect(repo.signOuts, 1);
    expect(find.byType(LoginView), findsOneWidget);
    expect(app.container.read(mfaChallengeProvider), isFalse);
    expect(app.container.read(authNotifierProvider).value, isNull);
  });

  testWidgets('an expired restricted session goes back to the login',
      (tester) async {
    final repo = _Repo()
      ..onVerify = (_) => const Left(
            AuthFailure(message: 'RAW SERVER TEXT', code: 401),
          );
    final app = await _start(tester, repo);
    await _logIn(tester);

    await _typeCode(tester, '123456');

    expect(repo.signOuts, 1);
    expect(find.byType(LoginView), findsOneWidget);
    expect(
      find.text('Tu inicio de sesión venció. Vuelve a iniciar sesión.'),
      findsOneWidget,
    );
    expect(app.container.read(mfaChallengeProvider), isFalse);
  });

  testWidgets('a lock shows its own message and keeps the screen',
      (tester) async {
    final repo = _Repo()
      ..onVerify = (_) => const Left(
            AuthFailure(
              message: 'RAW SERVER TEXT',
              code: 429,
              errorCode: kMfaLockedErrorCode,
            ),
          );
    await _start(tester, repo);
    await _logIn(tester);

    await _typeCode(tester, '123456');

    expect(find.byType(MfaChallengeView), findsOneWidget);
    expect(
        find.textContaining('Demasiados códigos incorrectos'), findsOneWidget);
    expect(find.textContaining('RAW SERVER TEXT'), findsNothing);
    expect(repo.signOuts, 0);
  });

  testWidgets('a cold start with a restricted session asks for the code again',
      (tester) async {
    final repo = _Repo()
      ..signedIn = true
      ..restricted = true
      ..meLatency = false;
    final app = await _start(tester, repo);

    expect(find.byType(MfaChallengeView), findsOneWidget);
    expect(repo.signOuts, 0);
    expect(app.container.read(authNotifierProvider).value, isNull);
  });

  testWidgets('without a challenge the code screen sends to the login',
      (tester) async {
    final repo = _Repo();
    final app = await _start(tester, repo);

    app.router.go(RouteNames.mfaChallenge);
    await _settle(tester);

    expect(find.byType(MfaChallengeView), findsNothing);
    expect(find.byType(LoginView), findsOneWidget);
  });
}
