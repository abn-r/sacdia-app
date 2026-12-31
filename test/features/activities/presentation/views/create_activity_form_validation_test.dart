import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sacdia_app/features/activities/domain/entities/create_activity_request.dart';
import 'package:sacdia_app/features/activities/domain/entities/activity.dart';
import 'package:sacdia_app/features/activities/presentation/providers/activities_providers.dart';
import 'package:sacdia_app/features/activities/presentation/views/edit_activity_view.dart';
import 'package:sacdia_app/features/activities/presentation/views/create_activity_view.dart';
import 'package:sacdia_app/features/activities/presentation/widgets/activity_form_widgets.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';
import 'package:sacdia_app/providers/catalogs_provider.dart';
import 'package:sacdia_app/shared/models/catalogs/activity_type_model.dart';
import 'package:sacdia_app/shared/models/catalogs/ecclesiastical_year_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../support/riverpod_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> translations;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('es');
    await EasyLocalization.ensureInitialized();
    translations = jsonDecode(
      await File('assets/translations/es.json').readAsString(),
    ) as Map<String, dynamic>;
  });

  testWidgets(
    'submitting from the bottom still validates the off-screen name field',
    (tester) async {
      // Short viewport so the name field scrolls off-screen.
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        testProviderScope(
          overrides: [
            activityTypesProvider.overrideWith(
              (ref) async => const [
                ActivityTypeModel(
                    activityTypeId: 1, code: 'R', name: 'Regular'),
              ],
            ),
            currentEcclesiasticalYearProvider.overrideWith((ref) async => null),
            clubContextProvider.overrideWith((ref) async => null),
            clubSectionsForActivityProvider.overrideWith((ref) async => []),
          ],
          child: EasyLocalization(
            supportedLocales: const [Locale('es')],
            path: 'assets/translations',
            fallbackLocale: const Locale('es'),
            assetLoader: _TestAssetLoader(translations),
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                home: const CreateActivityView(clubId: 1, clubSectionId: 2),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final saveButton = find.text('Crear Actividad');
      await tester.scrollUntilVisible(
        saveButton,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Nombre de la actividad'), findsNothing,
          reason: 'name field label should be scrolled away');

      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('El nombre es requerido'), findsOneWidget);
    },
  );

  testWidgets('the date is required: saving without one flags the field',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(translations));
    await tester.pumpAndSettle();

    final dateLabel = find.text('Fecha *');
    await tester.scrollUntilVisible(
      dateLabel,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Elige la fecha de la actividad'), findsNothing);

    final saveButton = find.text('Crear Actividad');
    await tester.scrollUntilVisible(
      saveButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Elige la fecha de la actividad'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Elige la fecha de la actividad'), findsOneWidget);
  });

  testWidgets('the title is sentence case and has no subtitle', (tester) async {
    await tester.pumpWidget(_app(translations));
    await tester.pumpAndSettle();

    expect(find.text('Nueva actividad'), findsOneWidget);
    expect(find.text('Completa los datos de la actividad'), findsNothing);
  });

  testWidgets('the edit title is sentence case and has no subtitle',
      (tester) async {
    await tester.pumpWidget(
      _app(
        translations,
        home: EditActivityView(
          activity: Activity(
            id: 9,
            name: 'Caminata',
            activityPlace: 'Parque',
            activityType: 1,
            platform: 0,
            active: true,
            clubSectionId: 2,
            clubTypeId: 3,
            activityDate: DateTime(2026, 12, 1),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Editar actividad'), findsOneWidget);
    expect(find.text('Modifica los datos de la actividad'), findsNothing);
  });

  testWidgets('a virtual activity does not ask for a place on the map',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app(translations));
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Seleccionar lugar en el mapa'),
      300,
      scrollable: scrollable,
    );
    expect(find.text('Seleccionar lugar en el mapa'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Virtual'), 300,
        scrollable: scrollable);
    await tester.tap(find.text('Virtual'));
    await tester.pumpAndSettle();

    expect(find.text('Seleccionar lugar en el mapa', skipOffstage: false),
        findsNothing);
  });

  testWidgets(
      'editing a virtual activity hides the place, and switching it to in '
      'person asks for a real one', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        translations,
        home: EditActivityView(
          activity: Activity(
            id: 9,
            name: 'Reunión',
            activityPlace: 'Virtual',
            activityType: 1,
            platform: 1,
            active: true,
            clubSectionId: 2,
            clubTypeId: 3,
            lat: 0,
            longitude: 0,
            linkMeet: 'https://meet.example.com/abc',
            activityDate: DateTime(2026, 12, 1),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Seleccionar lugar en el mapa', skipOffstage: false),
        findsNothing);

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Presencial'), 300,
        scrollable: scrollable);
    await tester.tap(find.text('Presencial'));
    await tester.pumpAndSettle();

    // The stored (0, 0) is not a pin: the field is empty, not «Virtual».
    expect(find.text('Seleccionar lugar en el mapa', skipOffstage: false),
        findsOneWidget);
  });

  testWidgets('a virtual activity can be saved without an image',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final spy = _SpyCreateNotifier();
    await tester.pumpWidget(
      _app(
        translations,
        extraOverrides: [
          createActivityNotifierProvider.overrideWith(() => spy)
        ],
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    await tester.enterText(find.byType(TextFormField).first, 'Reunión virtual');

    await tester.scrollUntilVisible(find.text('Virtual'), 300,
        scrollable: scrollable);
    await tester.tap(find.text('Virtual'));
    await tester.pumpAndSettle();

    // The image picker is still offered, as an optional field.
    expect(find.text('Imagen de la actividad'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Fecha *'), 300,
        scrollable: scrollable);
    await tester.tap(find.text('Seleccionar fecha').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();

    final saveButton = find.text('Crear Actividad');
    await tester.scrollUntilVisible(saveButton, 300, scrollable: scrollable);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Selecciona una imagen para la actividad virtual'),
        findsNothing);
    expect(spy.createCalls, 1);
    expect(spy.lastPlatform, 1);
    expect(spy.lastImage, isNull);
  });

  testWidgets('the date picker reaches December 31 of the ecclesiastical year',
      (tester) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final year = DateTime.now().year;

    await tester.pumpWidget(_app(
      translations,
      year: EcclesiasticalYearModel(
        ecclesiasticalYearId: 1,
        name: '$year',
        // The API sends civil days as UTC midnight.
        startDate: DateTime.utc(year),
        endDate: DateTime.utc(year, 12, 31),
        active: true,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ActivityDatePickerField).first);
    await tester.pumpAndSettle();

    final picker =
        tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.lastDate, DateTime(year, 12, 31));
  });
}

class _SpyCreateNotifier extends CreateActivityNotifier {
  int createCalls = 0;
  int? lastPlatform;
  String? lastImage;

  @override
  Future<bool> create({
    required int clubId,
    required CreateActivityRequest request,
  }) async {
    createCalls++;
    lastPlatform = request.platform;
    lastImage = request.image;
    return false;
  }
}

Widget _app(
  Map<String, dynamic> translations, {
  Widget? home,
  EcclesiasticalYearModel? year,
  List<Override> extraOverrides = const [],
}) =>
    testProviderScope(
      overrides: [
        activityTypesProvider.overrideWith(
          (ref) async => const [
            ActivityTypeModel(activityTypeId: 1, code: 'R', name: 'Regular'),
          ],
        ),
        currentEcclesiasticalYearProvider.overrideWith((ref) async => year),
        clubContextProvider.overrideWith((ref) async => null),
        clubSectionsForActivityProvider.overrideWith((ref) async => []),
        ...extraOverrides,
      ],
      child: EasyLocalization(
        supportedLocales: const [Locale('es')],
        path: 'assets/translations',
        fallbackLocale: const Locale('es'),
        assetLoader: _TestAssetLoader(translations),
        child: Builder(
          builder: (context) => MaterialApp(
            locale: context.locale,
            localizationsDelegates: context.localizationDelegates,
            supportedLocales: context.supportedLocales,
            home: home ?? const CreateActivityView(clubId: 1, clubSectionId: 2),
          ),
        ),
      ),
    );

class _TestAssetLoader extends AssetLoader {
  const _TestAssetLoader(this.translations);

  final Map<String, dynamic> translations;

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    return translations;
  }
}
