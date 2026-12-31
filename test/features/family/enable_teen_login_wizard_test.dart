import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/auth/acting_for_session.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/widgets/sac_back_button.dart';
import 'package:sacdia_app/core/widgets/sac_frosted_footer.dart';
import 'package:sacdia_app/features/family/data/models/dependent_models.dart';
import 'package:sacdia_app/features/family/domain/entities/dependent.dart';
import 'package:sacdia_app/features/family/domain/entities/supervised_login.dart';
import 'package:sacdia_app/features/family/presentation/views/enable_teen_login_wizard.dart';

import 'family_fixtures.dart';
import 'family_test_harness.dart';

DependentDetail _detail({
  int age = 14,
  bool milestone = true,
  String consent = 'verified',
  String accessMode = 'guardian_managed',
}) =>
    FamilyJson.detail(
      detailJson(
        age: age,
        consent: consent,
        ageMilestoneReached: milestone,
        accessMode: accessMode,
        guardians: [guardianJson(consent: consent)],
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  late FakeFamilyRepository repo;
  late FakeAuthNotifier auth;
  late List<String> clipboard;

  setUp(() {
    repo = FakeFamilyRepository();
    auth = FakeAuthNotifier();
    clipboard = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<({GoRouter router, ProviderContainer container})> pump(
    WidgetTester tester, {
    ActingForSession? session,
  }) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = await pumpFamilyApp(
      tester,
      overrides: [
        ...familyOverrides(repo: repo, auth: auth),
        if (session != null)
          actingForSessionProvider.overrideWithValue(session),
      ],
      initialLocation: '/family',
      routes: [
        stubRoute('/family'),
        GoRoute(
          path: '/family/:dependentId/teen-login',
          builder: (_, state) => EnableTeenLoginWizard(
            dependentId: state.pathParameters['dependentId']!,
          ),
        ),
      ],
    );
    unawaited(router.push('/family/ana-1/teen-login'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(EnableTeenLoginWizard)),
    );
    return (router: router, container: container);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> fillPasswords(
    WidgetTester tester, {
    String password = 'Password123!x',
    String confirm = 'Password123!x',
    String? email,
  }) async {
    final fields = find.byType(TextFormField);
    var i = 0;
    if (email != null) await tester.enterText(fields.at(i++), email);
    await tester.enterText(fields.at(i++), password);
    await tester.enterText(fields.at(i), confirm);
    await tester.pump();
  }

  String location(GoRouter router) =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  group('eligibility', () {
    testWidgets('a 12-year-old has no wizard, only the explanation',
        (tester) async {
      repo.detail = Right(_detail(age: 12, milestone: false));
      await pump(tester);

      expect(
          find.text('Ana aún no puede tener acceso propio.'), findsOneWidget);
      expect(find.text('Con un usuario'), findsNothing);
      expect(find.text('Activar acceso'), findsNothing);
    });

    testWidgets('a pending guardian cannot use the wizard', (tester) async {
      repo.detail = Right(_detail(consent: 'pending'));
      await pump(tester);

      expect(find.text('Con un usuario'), findsNothing);
    });

    testWidgets('a minor who already has an own login cannot enable it again',
        (tester) async {
      repo.detail = Right(_detail(accessMode: 'supervised_login'));
      await pump(tester);

      expect(find.text('Con un usuario'), findsNothing);
    });
  });

  Future<void> goBack(WidgetTester tester) async {
    await tester.tap(find.byType(SacBackButton));
    await tester.pumpAndSettle();
  }

  group('handle flow', () {
    setUp(() => repo.detail = Right(_detail()));

    testWidgets('step 1 says what changes before asking anything',
        (tester) async {
      await pump(tester);

      expect(find.text('Acceso propio para Ana'), findsOneWidget);
      expect(find.text('Paso 1 de 2'), findsOneWidget);

      // The irreversible part first, as a panel that is not tappable.
      final panel = find.byKey(const ValueKey('wizard_stop_panel'));
      expect(panel, findsOneWidget);
      expect(find.text('Dejarás de actuar por Ana'), findsOneWidget);
      expect(
        find.textContaining('Sus teléfonos vinculados se desvinculan.'),
        findsOneWidget,
      );
      expect(
        find.descendant(of: panel, matching: find.byType(InkWell)),
        findsNothing,
        reason: 'the panel is read-only (no chevron)',
      );

      // The only decision: two selectable rows.
      expect(find.text('¿CÓMO ENTRARÁ ANA?'), findsOneWidget);
      expect(find.byKey(const ValueKey('method_handle')), findsOneWidget);
      expect(find.text('Con un usuario'), findsOneWidget);
      expect(
          find.text('Creamos un usuario; no necesita correo.'), findsOneWidget);
      expect(find.byKey(const ValueKey('method_email')), findsOneWidget);
      expect(find.text('Con su correo'), findsOneWidget);
      expect(
          find.text('Entra con su propio correo electrónico.'), findsOneWidget);

      // What the guardian keeps, read-only.
      expect(find.text('SIGUES SIENDO SU TUTOR'), findsOneWidget);
      expect(find.text('Verás su resumen'), findsOneWidget);
      expect(find.text('Controlas su acceso'), findsOneWidget);

      // The old "Antes de activar" cards are gone.
      expect(find.text('Antes de activar'), findsNothing);
      expect(find.text('Volver'), findsNothing);
      expect(find.text('Siguiente'), findsOneWidget);
      expect(repo.enableCalls, isEmpty);
    });

    testWidgets('walks two steps and shows the generated handle',
        (tester) async {
      await pump(tester);

      await tapText(tester, 'Siguiente');

      // 2. datos: sin campo de correo, con la acción final y su consecuencia
      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(
        find.text(
          'Mínimo 12 caracteres, con mayúscula, minúscula, número y un '
          'símbolo (por ejemplo - ! ? @).',
        ),
        findsOneWidget,
      );
      expect(
          find.text('Al activar dejarás de actuar por Ana.'), findsOneWidget);
      expect(find.byType(SacFrostedFooter), findsOneWidget);
      await fillPasswords(tester);
      expect(repo.enableCalls, isEmpty);
      await tapText(tester, 'Activar acceso');

      // Resultado
      expect(repo.enableCalls, [
        (
          dependentId: 'ana-1',
          method: SupervisedLoginMethod.handle,
          password: 'Password123!x',
          email: null,
        ),
      ]);
      expect(find.text('Acceso activado'), findsOneWidget);
      expect(find.text('Ana ya puede entrar con su propio usuario.'),
          findsOneWidget);
      expect(find.text('PARA ENTRAR'), findsOneWidget);
      expect(find.text('Usuario'), findsOneWidget);
      expect(find.text('ana-7kq4m9'), findsOneWidget);
      expect(find.text('Contraseña'), findsOneWidget);
      expect(find.text('La que elegiste'), findsOneWidget);
      expect(find.text('Teléfonos desvinculados'), findsNothing);
      expect(find.text('QUÉ SIGUE'), findsOneWidget);
      expect(find.text('Dale su usuario y contraseña'), findsOneWidget);
      expect(find.text('La contraseña no se vuelve a mostrar'), findsOneWidget);
      expect(find.text('Gestiónalo en Mi familia'), findsOneWidget);
      expect(find.text('Ana › Acceso'), findsOneWidget);
      expect(find.text('Listo'), findsOneWidget);
      // Sin atrás: ya no hay paso que deshacer.
      expect(find.byType(SacBackButton), findsNothing);
    });

    testWidgets('the result counts the phones that were unlinked',
        (tester) async {
      repo.enabled = const Right(
        EnabledSupervisedLogin(
          supervisedLogin: SupervisedLoginInfo(
            method: SupervisedLoginMethod.handle,
            loginHandle: 'ana-7kq4m9',
          ),
          devicesRevoked: 2,
        ),
      );
      await pump(tester);
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester);
      await tapText(tester, 'Activar acceso');

      expect(find.text('Teléfonos desvinculados'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('the result lets the guardian copy the handle', (tester) async {
      await pump(tester);
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester);
      await tapText(tester, 'Activar acceso');

      await tester.tap(find.byKey(const ValueKey('wizard_copy')));
      await tester.pumpAndSettle();

      expect(clipboard, ['ana-7kq4m9']);
      expect(find.text('Usuario copiado'), findsOneWidget);
    });

    testWidgets('a weak password stops at the credentials step',
        (tester) async {
      await pump(tester);
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester, password: 'corta', confirm: 'corta');
      await tapText(tester, 'Activar acceso');

      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(repo.enableCalls, isEmpty);
    });

    testWidgets('a mismatched confirmation stops at the credentials step',
        (tester) async {
      await pump(tester);
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester, confirm: 'Password124!x');
      await tapText(tester, 'Activar acceso');

      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(repo.enableCalls, isEmpty);
    });

    testWidgets('back from step 2 returns to step 1 and keeps what was typed',
        (tester) async {
      await pump(tester);
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester);
      expect(find.text('Paso 2 de 2'), findsOneWidget);

      await goBack(tester);
      expect(find.text('Paso 1 de 2'), findsOneWidget);
      expect(find.text('Dejarás de actuar por Ana'), findsOneWidget);

      await tapText(tester, 'Siguiente');
      final first = tester.widget<TextFormField>(
        find.byType(TextFormField).first,
      );
      expect(first.controller?.text, 'Password123!x');
    });

    testWidgets('a server refusal is explained by code and stays on step 2',
        (tester) async {
      repo.enabled = const Left(
        ServerFailure(
          message: 'RAW',
          code: 422,
          errorCode: 'SUPERVISED_LOGIN_AGE_OUT_OF_RANGE',
        ),
      );
      await pump(tester);
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester);
      await tapText(tester, 'Activar acceso');

      expect(find.byKey(const ValueKey('wizard_error')), findsOneWidget);
      expect(find.textContaining('RAW'), findsNothing);
      expect(find.text('Paso 2 de 2'), findsOneWidget);
    });

    testWidgets('a rejected password is explained next to the button',
        (tester) async {
      repo.enabled = const Left(
        ServerFailure(
          message: 'RAW',
          code: 422,
          errorCode: 'SUPERVISED_LOGIN_PASSWORD_INVALID',
        ),
      );
      await pump(tester);
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester);
      await tapText(tester, 'Activar acceso');

      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(
        find.text('La contraseña no cumple los requisitos de seguridad.'),
        findsOneWidget,
      );
    });
  });

  group('email flow', () {
    setUp(() => repo.detail = Right(_detail()));

    testWidgets('asks for the email and sends it with the password',
        (tester) async {
      repo.enabled = const Right(
        EnabledSupervisedLogin(
          supervisedLogin: SupervisedLoginInfo(
            method: SupervisedLoginMethod.email,
            email: 'ana@example.com',
          ),
        ),
      );
      await pump(tester);
      await tapText(tester, 'Con su correo');
      await tapText(tester, 'Siguiente');

      expect(find.byType(TextFormField), findsNWidgets(3));
      await fillPasswords(tester, email: 'ana@example.com');
      await tapText(tester, 'Activar acceso');

      expect(repo.enableCalls.single.method, SupervisedLoginMethod.email);
      expect(repo.enableCalls.single.email, 'ana@example.com');
      expect(find.text('Ana ya puede entrar con su correo.'), findsOneWidget);
      expect(find.text('Correo'), findsOneWidget);
      expect(find.text('ana@example.com'), findsOneWidget);
      // Un acceso por correo no tiene usuario que copiar.
      expect(find.byKey(const ValueKey('wizard_copy')), findsNothing);
    });

    testWidgets('an invalid email stops at the credentials step',
        (tester) async {
      await pump(tester);
      await tapText(tester, 'Con su correo');
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester, email: 'no-es-un-correo');
      await tapText(tester, 'Activar acceso');

      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(repo.enableCalls, isEmpty);
    });

    testWidgets('an unavailable email is explained on step 2', (tester) async {
      repo.enabled = const Left(
        ServerFailure(
          message: 'RAW',
          code: 409,
          errorCode: 'SUPERVISED_LOGIN_EMAIL_UNAVAILABLE',
        ),
      );
      await pump(tester);
      await tapText(tester, 'Con su correo');
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester, email: 'ana@example.com');
      await tapText(tester, 'Activar acceso');

      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(find.text('Ese correo no está disponible. Prueba con otro.'),
          findsOneWidget);
    });
  });

  group('finishing', () {
    setUp(() => repo.detail = Right(_detail()));

    Future<void> activate(WidgetTester tester) async {
      await tapText(tester, 'Siguiente');
      await fillPasswords(tester);
      await tapText(tester, 'Activar acceso');
    }

    testWidgets('done returns to the family list', (tester) async {
      final h = await pump(tester);
      await activate(tester);

      await tapText(tester, 'Listo');

      expect(location(h.router), '/family');
      expect(auth.switchCalls, isEmpty);
    });

    testWidgets('while acting for this minor, it exits acting first',
        (tester) async {
      final session = ActingForSession()
        ..enter(const ActingDependent(userId: 'ana-1', firstName: 'Ana'));
      final h = await pump(tester, session: session);
      await activate(tester);

      await tapText(tester, 'Listo');

      expect(auth.switchCalls, [(id: null, firstName: null)]);
      expect(location(h.router), '/family');
    });

    testWidgets('acting for ANOTHER minor is left alone', (tester) async {
      final session = ActingForSession()
        ..enter(const ActingDependent(userId: 'luis-1', firstName: 'Luis'));
      await pump(tester, session: session);
      await activate(tester);

      await tapText(tester, 'Listo');

      expect(auth.switchCalls, isEmpty);
    });

    testWidgets('the result clears what was typed', (tester) async {
      await pump(tester);
      await activate(tester);

      // Ya no queda ningún campo con la contraseña en pantalla.
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Password123!x'), findsNothing);
    });

    testWidgets('the result cannot be left with the system back',
        (tester) async {
      final h = await pump(tester);
      await activate(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Acceso activado'), findsOneWidget);
      expect(location(h.router), '/family/ana-1/teen-login');
    });
  });
}
