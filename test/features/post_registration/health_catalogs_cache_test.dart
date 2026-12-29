import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/post_registration/data/datasources/personal_info_remote_data_source.dart';
import 'package:sacdia_app/features/post_registration/data/models/allergy_model.dart';
import 'package:sacdia_app/features/post_registration/data/models/disease_model.dart';
import 'package:sacdia_app/features/post_registration/data/models/medicine_model.dart';
import 'package:sacdia_app/features/post_registration/data/models/relationship_type_model.dart';
import 'package:sacdia_app/features/post_registration/presentation/providers/personal_info_providers.dart';
import 'package:sacdia_app/providers/catalogs_provider.dart';
import 'package:sacdia_app/providers/storage_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/riverpod_test_support.dart';

class _Datasource implements PersonalInfoRemoteDataSource {
  final calls = <String>[];

  @override
  Future<List<AllergyModel>> getAllergiesCatalog({
    CancelToken? cancelToken,
  }) async {
    calls.add('allergies');
    return const [
      AllergyModel(id: 1, name: 'Polen'),
      AllergyModel(id: 2, name: 'Otra', isOther: true),
    ];
  }

  @override
  Future<List<DiseaseModel>> getDiseasesCatalog({
    CancelToken? cancelToken,
  }) async {
    calls.add('diseases');
    return const [DiseaseModel(id: 3, name: 'Asma')];
  }

  @override
  Future<List<MedicineModel>> getMedicinesCatalog({
    CancelToken? cancelToken,
  }) async {
    calls.add('medicines');
    return const [MedicineModel(id: 4, name: 'Otro', isOther: true)];
  }

  @override
  Future<List<RelationshipTypeModel>> getRelationshipTypes({
    CancelToken? cancelToken,
  }) async {
    calls.add('relationships');
    return const [RelationshipTypeModel(id: 'r-1', name: 'Madre')];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late _Datasource datasource;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    datasource = _Datasource();
  });

  /// Cada contenedor equivale a abrir la app de nuevo con el mismo disco.
  Future<List<Object>> openApp() async {
    final container = createTestContainer(
      overrides: [
        personalInfoDataSourceProvider.overrideWithValue(datasource),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
    );
    Future<Object> read<T>(FutureProvider<List<T>> provider) async {
      final subscription = container.listen(provider, (_, __) {});
      final value = await container.read(provider.future);
      subscription.close();
      return value;
    }

    return [
      await read(allergiesCatalogProvider),
      await read(diseasesCatalogProvider),
      await read(medicinesCatalogProvider),
      await read(relationshipTypesProvider),
    ];
  }

  test('health catalogs are asked once and read from disk afterwards',
      () async {
    final first = await openApp();
    final second = await openApp();

    expect(second, first);
    expect(
      datasource.calls,
      ['allergies', 'diseases', 'medicines', 'relationships'],
    );
  });

  test('force sync asks for them again', () async {
    await openApp();
    final container = createTestContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    await bumpCatalogCacheGeneration(container.read(localStorageProvider));

    await openApp();

    expect(datasource.calls, hasLength(8));
  });
}
