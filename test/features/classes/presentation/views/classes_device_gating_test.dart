import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/providers/riverpod_aliases.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/certifications/presentation/providers/certifications_providers.dart';
import 'package:sacdia_app/features/classes/domain/entities/class_honor.dart';
import 'package:sacdia_app/features/classes/domain/entities/class_requirement.dart';
import 'package:sacdia_app/features/classes/domain/entities/class_with_progress.dart';
import 'package:sacdia_app/features/classes/presentation/catalog/class_catalog_providers.dart';
import 'package:sacdia_app/features/classes/presentation/providers/classes_providers.dart';
import 'package:sacdia_app/features/classes/presentation/views/classes_list_view.dart';
import 'package:sacdia_app/features/classes/presentation/views/requirement_detail_view.dart';
import 'package:sacdia_app/features/classes/presentation/widgets/class_detail_sections.dart';
import 'package:sacdia_app/features/classes/presentation/widgets/class_honor_actions.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/providers/investiture_requests_providers.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/widgets/own_investiture_row.dart';

import '../../../../support/l10n_test_support.dart';
import '../../../../support/riverpod_test_support.dart';

/// Cuenta de club con asignación activa: el único caso en que el menú
/// «Inscribir clase anterior» existe para una cuenta.
class _AccountAuth extends AuthNotifier {
  @override
  Future<UserEntity?> build() async => const UserEntity(
        id: 'user-1',
        authorization: AuthorizationSnapshot(
          clubAssignments: [
            AuthorizationGrant(
              assignmentId: 'a1',
              status: 'active',
              sectionId: 5,
            ),
          ],
          activeAssignmentId: 'a1',
        ),
      );
}

/// El teléfono vinculado, aun si el servidor mandara una asignación activa.
class _DeviceWithGrantAuth extends AuthNotifier {
  @override
  Future<UserEntity?> build() async => UserEntity(
        id: 'kid-1',
        principal: const PrincipalInfo(kind: PrincipalKind.linkedDevice),
        authorization: const AuthorizationSnapshot(
          clubAssignments: [
            AuthorizationGrant(
              assignmentId: 'a1',
              status: 'active',
              sectionId: 5,
            ),
          ],
          activeAssignmentId: 'a1',
        ),
      );
}

const _honor = ClassHonor(
  classHonorId: 1,
  relationType: ClassHonorRelationType.recommended,
  honorId: 7,
  honorName: 'Amarres',
  moduleId: 1,
);

const _honorRequirement = ClassRequirement(
  id: 4,
  name: 'Especialidad: Amarres',
  moduleId: 1,
  status: RequirementStatus.pendiente,
  linkedHonorId: 7,
  linkedHonorName: 'Amarres',
  linkedHonorCompleted: false,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required AuthNotifier Function() auth,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, __) => child)],
  );
  addTearDown(router.dispose);
  // La sesión ya está cargada (el router no monta estas pantallas antes).
  final container = createTestContainer(
    overrides: [
      authNotifierProvider.overrideWith(auth),
      userClassesProvider.overrideWith((ref) async => const []),
      classCatalogProvider.overrideWith((ref) async => const []),
      classHonorsProvider.overrideWith((ref, id) async => const [_honor]),
      ...overrides,
    ],
  );
  await container.read(authNotifierProvider.future);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadSpanishTranslations);

  group('Mis clases on a linked device', () {
    testWidgets('no enroll menu, no enroll CTA, no Explorar group',
        (tester) async {
      await _pump(
        tester,
        const ClassesListView(),
        auth: _DeviceWithGrantAuth.new,
      );

      expect(find.text('Inscribirme a otra clase'), findsNothing);
      expect(find.byTooltip('Más opciones'), findsNothing);
      expect(find.text('EXPLORAR'), findsNothing);
      expect(find.text('Clases por club'), findsNothing);
      expect(find.text('Certificaciones'), findsNothing);
    });

    testWidgets('an account keeps the enroll menu and Explorar',
        (tester) async {
      await _pump(
        tester,
        const ClassesListView(),
        auth: _AccountAuth.new,
        overrides: [
          certificationsAccessProvider.overrideWith((ref) async => true),
          userCertificationsProvider.overrideWith((ref) async => const []),
        ],
      );

      expect(find.byTooltip('Más opciones'), findsOneWidget);
      expect(find.text('Inscribirme a otra clase'), findsOneWidget);
      expect(find.text('EXPLORAR'), findsOneWidget);
      expect(find.text('Clases por club'), findsOneWidget);
    });

    testWidgets('certifications are not requested at all', (tester) async {
      // Sin overrides de certificaciones: si el provider pidiera la red,
      // fallaría al construir el repositorio real.
      await _pump(
        tester,
        const ClassesListView(),
        auth: _DeviceWithGrantAuth.new,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ClassesListView)),
      );
      expect(await container.read(certificationsAccessProvider.future), false);
      expect(await container.read(userCertificationsProvider.future), isEmpty);
    });
  });

  group('class screens on a linked device', () {
    testWidgets('recommended honors section shows like for an adult',
        (tester) async {
      await _pump(
        tester,
        const Scaffold(body: ClassRecommendedHonorsSection(classId: 3)),
        auth: _DeviceWithGrantAuth.new,
      );
      expect(
          find.byKey(const ValueKey('class-honors-section')), findsOneWidget);
    });

    testWidgets('recommended honors section shows for an account',
        (tester) async {
      await _pump(
        tester,
        const Scaffold(body: ClassRecommendedHonorsSection(classId: 3)),
        auth: _AccountAuth.new,
      );
      expect(
          find.byKey(const ValueKey('class-honors-section')), findsOneWidget);
    });

    testWidgets('module honor row offers the honor button on the device too',
        (tester) async {
      await _pump(
        tester,
        const Scaffold(body: ClassHonorActionsRow(honor: _honor)),
        auth: _DeviceWithGrantAuth.new,
      );
      expect(find.text('Amarres'), findsOneWidget);
      expect(find.text('Inscribir'), findsOneWidget);

      await _pump(
        tester,
        const Scaffold(body: ClassHonorActionsRow(honor: _honor)),
        auth: _AccountAuth.new,
      );
      expect(find.text('Inscribir'), findsOneWidget);
    });

    testWidgets('linked-honor requirement has the «go to honor» button',
        (tester) async {
      Future<void> pumpReq(AuthNotifier Function() auth) => _pump(
            tester,
            const RequirementDetailView(
              requirement: _honorRequirement,
              classId: 3,
              enrollmentId: 55,
            ),
            auth: auth,
            overrides: [
              classWithProgressProvider.overrideWith(
                (ref, query) async => const ClassWithProgress(
                  id: 3,
                  name: 'Amigo',
                  clubTypeId: 2,
                  enrollmentId: 55,
                ),
              ),
            ],
          );

      await pumpReq(_DeviceWithGrantAuth.new);
      expect(find.byKey(const ValueKey('linked-honor-card')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('requirement-go-honor')), findsOneWidget);

      await pumpReq(_AccountAuth.new);
      expect(
          find.byKey(const ValueKey('requirement-go-honor')), findsOneWidget);
    });

    testWidgets('investiture row: invested shows without history or link',
        (tester) async {
      var historyCalls = 0;
      await _pump(
        tester,
        const Scaffold(
          body: OwnInvestitureRow(classId: 3, enrollmentInvested: true),
        ),
        auth: _DeviceWithGrantAuth.new,
        overrides: [
          ownInvestitureHistoryProvider.overrideWith((ref) async {
            historyCalls++;
            return const [];
          }),
        ],
      );
      expect(historyCalls, 0);
      expect(find.byKey(const ValueKey('own-row-invested-registered')),
          findsOneWidget);
      expect(find.byType(InkWell), findsNothing);
    });

    testWidgets('investiture row: nothing if not invested', (tester) async {
      await _pump(
        tester,
        const Scaffold(
          body: OwnInvestitureRow(classId: 3, enrollmentInvested: false),
        ),
        auth: _DeviceWithGrantAuth.new,
      );
      expect(find.byType(OwnInvestitureRow), findsOneWidget);
      expect(find.byKey(const ValueKey('own-row-invested-registered')),
          findsNothing);
    });
  });
}
