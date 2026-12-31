# SACDIA App - Aplicación Móvil

App móvil Flutter para iOS y Android, organizada por features con capas data/domain/presentation.

## Comandos

```bash
flutter pub get         # Instalar dependencias
flutter run             # Ejecutar en emulador/device
flutter build apk       # Build Android
flutter build ios       # Build iOS
flutter test            # Tests
flutter analyze         # Analyzer
dart format .           # Formato (CI lo exige con --set-exit-if-changed)
```

## Estructura

```
lib/
├── main.dart           - Bootstrap: Sentry, Firebase, Hive, EasyLocalization, PostHog
├── core/
│   ├── analytics/      - PostHog
│   ├── auth/           - AppAuthService (tokens en FlutterSecureStorage)
│   ├── authorization/  - Screen catalog (espejo del admin)
│   ├── config/         - router.dart (go_router), route_names.dart, cache_config.dart
│   ├── constants/      - app_constants.dart, maps_constants.dart
│   ├── network/, errors/, notifications/, realtime/, storage/, theme/, widgets/, …
├── features/<feature>/ - 49 features; cada una con data/, domain/ y presentation/
│                         (home solo tiene presentation/)
├── shared/             - data, models y widgets compartidos
└── providers/          - Providers globales (dio, storage, catálogos, caché JSON)
```

Ejemplos de features: `auth`, `biometric`, `dashboard`, `activities`, `classes`, `honors`, `master_honors`, `certifications`, `investiture`, `members`, `units`, `finances`, `camporees`, `qr`, `virtual_card`, `monthly_reports`, `rankings`, `post_registration`, `supervision`. La lista completa es `ls lib/features`.

## Stack

- **Framework**: Flutter 3.47 (CI fija `3.47.9`, Dart 3.13; SDK Dart `^3.6.1` en pubspec). Android: Gradle 9.4.1, AGP 9.2.1 (primera con API 37), Kotlin 2.4.0, Java 17, `compileSdk = 37` en la app (lo pide `permission_handler` 13; `targetSdk` sigue en el default de Flutter), con `android.newDsl=false` y `android.builtInKotlin=false` como la plantilla de Flutter 3.47
- **Arquitectura**: features con capas data/domain/presentation (Clean Architecture por feature)
- **State / DI**: Riverpod 3.x (`flutter_riverpod`, ver «Riverpod 3.x»)
- **Navegación**: `go_router` (`lib/core/config/router.dart`, `routerProvider`)
- **HTTP**: Dio
- **Almacenamiento local**:
  - Tokens: `FlutterSecureStorage` (`lib/core/auth/app_auth_service.dart`, `lib/core/storage/secure_storage.dart`)
  - Caché de catálogos y resúmenes: `SharedPreferences` y caché JSON en archivo (`lib/core/storage/json_file_cache.dart`, `cache_first.dart`)
  - Hive: solo borradores de certificación (`main.dart`, `features/certifications/data/local/`)
- **Archivos**: Cloudflare R2 vía URLs firmadas del backend
- **Auth**: AppAuthService — JWT HS256 emitido por el backend (Better Auth). Login biométrico con `local_auth` (`features/biometric`)
- **i18n**: `easy_localization` (`assets/translations/`: es, en, fr, pt-BR)
- **Push**: Firebase Cloud Messaging (+ Firebase App Check)
- **Observabilidad**: Sentry (`sentry_flutter`) y PostHog (`posthog_flutter`)
- **Modelos**: `freezed` + `json_serializable` (build_runner)
- **UI**: Hugeicons, `fl_chart`, `showcaseview` (onboarding contextual)

## Migraciones y cambios recientes

### Google Maps (reemplaza flutter_map)
- **Paquetes**: `google_maps_flutter` + `geolocator` (flutter_map eliminado)
- **API Keys**: Configuradas en `ios/Runner/AppDelegate.swift` (`GMSServices.provideAPIKey`) y `android/app/src/main/AndroidManifest.xml` (`com.google.android.geo.API_KEY`)
- **iOS simulator**: Requiere `GMSServices.setMetalRendererEnabled(false)` para renderizar correctamente
- **`liteModeEnabled: true`**: Solo funciona en Android — causa mapa en blanco en iOS, no usar en iOS
- **Vistas afectadas**: `LocationPickerView` (selector de ubicacion), `ActivityHeroSection` (hero en detalle de actividad)
- **Geolocator**: Centra el mapa en la ubicacion del usuario al abrir el picker

### Realtime cache invalidation (FCM)
- **Módulo**: `lib/core/realtime/` — contiene `RealtimeResourceRegistry`, `RealtimeInvalidationHandler`, `RealtimeRef` adapter y `feature_flags.dart`.
- **Feature flag**: `RealtimeFeatureFlags.realtimeInvalidationEnabled` (`bool.fromEnvironment('REALTIME_INVALIDATION_ENABLED')`, default `false`) — bloquea ambos paths si está desactivado. Se activa con `--dart-define=REALTIME_INVALIDATION_ENABLED=true`.
- **Path foreground**: `PushNotificationService._handleForegroundMessage` intercepta `data['type'] == 'cache_invalidate'` ANTES del guard que descarta mensajes sin notificación visible.
- **Path background**: `firebaseMessagingBackgroundHandler` guarda el payload en `SharedPreferences` (`pending_realtime_invalidations`); se drena al volver al frente via observer `AppLifecycleState.resumed` en el root `MyApp`.
- **Section guard**: el registry ignora el payload si el `sectionId` no coincide con el `clubContextProvider.sectionId` activo.
- **Registry**: recursos `'activities'` (`clubActivitiesProvider(ClubActivitiesParams(clubId, null))`) y `'members'`.
- **Contrato backend**: ver `sacdia-backend/src/notifications/notifications.processor.ts` (`handleRealtimeInvalidate`).

### Actividades conjuntas
- **`CreateActivityView`**: Toggle "Actividad conjunta" (`_JointActivityToggle`) visible solo para directores. Al activarlo muestra un picker de secciones con `SacFilterChip` y exige al menos 2 secciones.
- **`EditActivityView`**: Soporta edicion de actividades conjuntas — carga secciones existentes y permite modificar.
- **Auto-deteccion de seccion**: Para no-directores, la app resuelve la seccion automaticamente desde `ClubContext` (enriquecido con `club_type_name` desde grants). No se muestra selector de tipo de club.
- **Entidades**: `ActivityInstance` (value object), `ClubSectionModel` (modelo de seccion con `clubSectionId`, `clubTypeId`, `clubTypeName`).

## Variables de entorno (`--dart-define`)

| Clave | Dónde | Uso |
| --- | --- | --- |
| `API_BASE_URL` | `lib/core/constants/app_constants.dart` | **Obligatoria en release** y debe ser HTTPS (`AppConstants.resolveBaseUrl` lanza `StateError`). En debug/profile cae a `http://localhost:3000/api/v1`. CI la toma del secret `API_BASE_URL`. |
| `GOOGLE_MAPS_API_KEY` | `lib/core/constants/maps_constants.dart` | Solo Static Maps REST. El SDK interactivo usa `-P GOOGLE_MAPS_API_KEY` (Android) y `AppDelegate.swift` (iOS). |
| `POSTHOG_PROJECT_TOKEN` | `lib/core/analytics/posthog_analytics.dart` | Opcional; si falta usa el token público incluido. |
| `REALTIME_INVALIDATION_ENABLED` | `lib/core/realtime/feature_flags.dart` | Opcional (default `false`). |
| `SAC_DEBUG_PROFILE_BUILDS`, `SAC_DEBUG_PROFILE_PAINTS`, `SAC_DEBUG_REPAINT_RAINBOW` | `lib/main.dart` | Flags de diagnóstico de rendimiento. |

```bash
flutter build apk --release \
  --dart-define=API_BASE_URL=https://<host>/api/v1 \
  --dart-define=GOOGLE_MAPS_API_KEY=<key> \
  -P GOOGLE_MAPS_API_KEY=<key>
```

Google Maps en Android también requiere `android/secrets.properties` (ver `android/secrets.properties.example`).

## Authorization (screen catalog)

Hermano Dart de `sacdia-admin/src/lib/auth/screen-catalog/`. Entrada: `lib/core/authorization/`. Quick access, tabs Clases/Actividades y el router usan `canViewScreen(screenId)`. Paridad: `test/fixtures/screen-catalog.snapshot.json` vs `dumpAppCatalog()` en admin (`screen-catalog.app.test.ts`). Regenerar el fixture cuando cambie un gate `app` en TS y copiar el registro Dart.

### Capacidades (fase 7 RBAC)
- **Modelo**: `AuthorizationSnapshot.capabilities` (claves `a.b` de `lib/core/authorization/generated/capability_keys.dart`, generado desde el backend; no se edita a mano), `territory` y `assignableGlobalRoles`. Un servidor sin `capabilities` equivale a lista vacía (deny).
- **Pregunta canónica**: `hasCapability(user, 'club.active_director')` (`authorization_utils.dart`). La app NO compara nombres de rol para decidir acceso; `test/core/authorization/generated_catalog_parity_test.dart` exige que toda capacidad referenciada en `lib/` exista en el catálogo. Los gates `app-section-investiture`, `app-investiture-authorizer` y `coordinator-hub` son `CapabilityGate(capability: ...)`.
- **Guard de rutas**: `lib/core/config/route_screen_policy.dart` mapea patrón de ruta → `screenId`; el redirect global de `router.dart` manda a `RouteNames.accessDenied` (`AccessDeniedView`) como ÚLTIMO paso, después de los gates por modo de sesión. `/access-denied` está permitida en todas las políticas de modo.
- **Snapshot obsoleto**: una sesión restaurada sin red lleva `UserEntity.authorizationStale == true`; `AuthorizationStaleInterceptor` (cableado en `dio_provider.dart`) rechaza POST/PUT/PATCH/DELETE con `code: AUTHORIZATION_STALE` (`errors.authorization_stale`) hasta que `/auth/me` responda. No toca GET ni `/auth/*`, ni `ACTING_FOR_*`/`PRINCIPAL_SCOPE_*`. Al arrancar sin red (`AppBootstrapNotifier`), una cuenta con club entra con su concesión y permisos guardados; una sin club (supervisión, coordinación, pastor) entra con sus capacidades guardadas, sin territorio (vuelve con `onConnectivityRestored`). Sin nada de eso la app muestra «No pudimos conectar con el servidor» (`AppBootstrapErrorKind.serverUnreachable`), y «Reintentar» con el servidor caído conserva la sesión.
- **Refresco**: `AuthNotifier.refreshAuthorization()` en `didChangeAppLifecycleState(resumed)` (todos los modos) y por push silencioso `{type: 'cache_invalidate', resource: 'authorization'}` (sin `sectionId`); publica solo si cambia la autorización.
- **403 unificado**: `lib/core/errors/forbidden.dart` (`isForbiddenFailure`, `ForbiddenView`). Nunca clasifica `ACTING_FOR_*` ni `PRINCIPAL_SCOPE_*`.

## Perfiles familiares (tutor y menores)

Un tutor puede crear y gestionar perfiles de menores (sin cuenta propia) y "actuar por" ellos. Backend: guardas `acting-for` y módulo `guardianships` (ver `../sacdia-backend/src/common/guards/README.md`).

### Actuar por (acting-for)

- **Sesión solo en memoria**: `ActingForSession` (`lib/core/auth/acting_for_session.dart`, `actingForSessionProvider`). Nunca se escribe en disco: al matar la app siempre se arranca como el tutor. Lleva `generation`, que sube en cada `enter`/`exit`.
- **Encabezado**: `X-Acting-For: <user_id del menor>` se inyecta SOLO en `AuthInterceptor.onRequest` (único punto). No lo añadas a mano en datasources.
- **Exenciones**: `AuthInterceptor.actingForSkipPrefixes` (`/auth/refresh|logout|login|register`, `/guardianships`, `/fcm-tokens`, `/users/me/fcm-tokens`, `/notifications/preferences`, `/users/me/notification-preferences`, `/users/me/data-export`) nunca llevan el encabezado. Una llamada concreta lo omite con `Options(extra: {AuthInterceptor.skipActingForKey: true})`; `FamilyRemoteDataSourceImpl` lo hace en todas las llamadas a `/guardianships` (el tutor gestiona la familia como tutor).
- **Token de generación**: `ActingGenerationInterceptor` sella cada petición con la generación vigente y rechaza como cancelación (`stale-acting-profile`) cualquier respuesta o error que llegue tras un cambio de perfil. Así los datos de Ana no llegan a la vista de Luis. El sello se pone en `AuthInterceptor.onRequest` en el mismo tramo síncrono que decide el encabezado (Dio encadena los interceptores con saltos al event loop); el reintento tras refrescar el token comprueba la generación antes de enviar y antes de entregar, y recalcula el encabezado. Todo Dio propio de una feature se crea con `buildAppDio(ref)` (`lib/providers/dio_provider.dart`) para llevar `onAuthExpired` y `onActingForbidden`.
- **`ActingErrorInterceptor`** (después del de generación, antes de `ErrorInterceptor`): ante `403 ACTING_FOR_FORBIDDEN` con `X-Acting-For` igual al menor vigente llama a `AuthNotifier.onActingForbidden` -> sale de actuar, vuelve al tutor y `ActingNoticeListener` muestra el aviso (`errors.acting_for_forbidden`). `ACTING_FOR_SCOPE_DENIED` pasa sin tocar: es un error de esa acción, no se sale del modo.
- **Errores de negocio**: leer solo `code` (y `message`). NUNCA `details`: el backend lo omite en producción. Helper: `lib/core/errors/business_error.dart`.
- **Cambio de perfil**: `AuthNotifier.switchProfile(id, {firstName})` devuelve `SwitchProfileOutcome`. Orden: foto del tutor, bandera `acting_dirty`, un bloque síncrono (`session.enter` + `purgeProfileScopeProviders` + `AsyncLoading`), purga de disco, `/auth/me` con el encabezado. Cualquier fallo vuelve al tutor (nunca cierra sesión ni restaura datos del menor desde caché). `switchProfile(null)` = salir.
- **403 en `/auth/me` actuando**: el datasource NO borra tokens si la petición llevaba `X-Acting-For` (si no, un `ACTING_FOR_FORBIDDEN` cerraría la sesión del tutor).
- **Mientras se actúa** no se cachea el usuario (`_cacheUser` es no-op), no se registra FCM ni se identifica en PostHog, y se ocultan sesiones, exportación de datos, cambio de contraseña y borrar cuenta (`actingDependentProvider`). `/family/**` redirige a home (`lib/core/config/acting_route_policy.dart`).
- **Limpieza en arranque en frío**: la bandera `acting_dirty` (`kActingDirtyPrefsKey`, única huella en disco, no identifica a nadie) se pone a `true` al actuar y a `false` al volver con cachés purgados. Si al arrancar sigue en `true` (la app murió actuando) y hay sesión, `AuthNotifier.build` purga los cachés de disco del perfil antes de continuar. El logout también limpia sesión, aviso y bandera.
- **Banner**: `ActingForBannerHost` se monta en el `builder` de `main.dart` ("Viendo como Ana") y cubre también el post-registro.
- **Semántica de Riverpod 3.x**: `state = AsyncLoading()` conserva el valor previo (`isLoading` y `isReloading` son `true`, `.value` devuelve el valor anterior), así que el aislamiento depende de `isLoading` + purga del registro + purga de disco, no de que `.value` sea null. `acting_switch_test.dart` fija esa semántica (si una versión futura la cambia, el test avisa). La purga invalida con `asReload: true`: con una invalidación normal `when()` seguiría pintando los datos del perfil anterior mientras recarga (`AsyncData(isLoading: true)`); como recarga pinta la carga. Un provider del registro se lee con `currentValue` (`lib/core/utils/extensions.dart`, `null` mientras una recarga arrastra el valor anterior), nunca con `.value`/`.hasValue`/`.requireValue`: `test/core/providers/profile_scope_value_reads_test.dart` falla si aparece uno (una lectura que ya descarta el perfil anterior lleva `// previous-value-checked: <motivo>` en la línea de arriba). Tampoco `when(skipLoadingOnReload: true)` sobre uno de ellos: su recarga es el cambio de perfil. Ver «Riverpod 3.x» más abajo.

### Riverpod 3.x (`flutter_riverpod ^3.4.3`)

- **`.value` en vez de `valueOrNull`**: `AsyncValue.value` devuelve el valor actual o el previo, y `null` si no hay (en 2.6 relanzaba el error de un `AsyncError`). `valueOrNull` ya no existe. Quien necesite que el error se propague usa `requireValue`, que en 3.x lo envuelve en `ProviderException` (el original está en `.exception`; leer `container.read(p.future)` sí lanza el error original). Un `AsyncError` con valor previo lo conserva en `.value`: `unwrapPrevious()` lo descarta.
- **Notifiers**: no hay `AutoDispose*Notifier` ni `*FamilyNotifier`. Un notifier `autoDispose` es `Notifier`/`AsyncNotifier` + `NotifierProvider.autoDispose(...)`; el argumento de una familia llega por constructor (`X(this.arg)`), no en `build(arg)`. `StateProvider` vive en `package:flutter_riverpod/legacy.dart`; `Override`, `ProviderOrFamily` y `ProviderListenable` se importan de `lib/core/providers/riverpod_aliases.dart`.
- **Reintento desactivado**: Riverpod 3 reintenta por defecto los providers que fallan (10 veces, ~38 s, estado `AsyncLoading`). La app lo apaga en el único `ProviderScope` raíz (`retry: appProviderRetry`, `lib/core/providers/app_provider_retry.dart`) y los tests, con los helpers de `test/support/riverpod_test_support.dart` (`createTestContainer`, `testProviderScope`). No construyas `ProviderContainer`/`ProviderScope` a mano en un test. Un provider concreto puede pedir su propio `retry:` si hace falta.
- **Métodos async en notifiers `autoDispose`**: si la vista solo hace `ref.read(x.notifier).metodo()` y nadie observa `x`, Riverpod 3 desecha el provider durante el `await` y el siguiente uso de `ref` o `state` lanza (`Cannot use the Ref ... after it has been disposed`): la acción falla en silencio. Todo método que toque `ref` o `state` después de un `await` va envuelto en `ref.keepAliveDuring(() async { ... })` (`lib/core/providers/keep_alive_during.dart`). Los tests deben llamar al método sin escuchar el provider; si lo escuchan, el fallo no aparece.
- **Igualdad y pausa**: un provider no notifica si el estado nuevo es `==` al anterior (los estados `Equatable` filtran reconstrucciones iguales; las transiciones de carga siguen siendo visibles). Los providers que escucha una ruta tapada se pausan hasta que vuelve.
- **Rutas tapadas**: invalidar un provider mientras su ruta está tapada, o justo al volver, es seguro desde flutter_riverpod 3.4.2 (en 3.3.2 saltaba en debug `setState() or markNeedsBuild() called during build`). `test/core/providers/riverpod_resume_test.dart` y `members_view_resume_test.dart` lo fijan.

### Registro de providers por perfil (regla obligatoria)

Todo provider con `keepAlive()` bajo `lib/features/**/providers/*.dart` vive en `lib/core/providers/profile_scope_registry.dart`, en uno de dos sitios:

1. `profileScopedKeepAliveEntries`: se invalida en cada cambio de perfil. Clave = símbolo que llama a `keepAlive()` (variable del provider, o nombre de la clase si se llama dentro de un notifier).
2. `catalogKeepAliveAllowlist`: catálogos o estado transitorio que no dependen de quién pregunta.

`test/core/providers/profile_scope_registry_test.dart` escanea el código y FALLA si aparece un `keepAlive()` que no esté en ninguno. Lo mismo rige para cualquier provider de estado SIN `autoDispose` (`StateProvider`, `Notifier`, `AsyncNotifier`, `FutureProvider`..., también con tipo explícito o como miembro `static`/`late`) bajo todo `lib/**`: va en `profileScopedStateEntries` (se invalida al cambiar de perfil) o en `nonAutoDisposeAllowlist` con el motivo por el que no depende del perfil; el mismo test falla si falta. Los `Provider` simples son derivados, salvo los que son dueños de estado mutable (notifier, caché, controlador, `onDispose`): el test los marca y cada uno se revisa a mano en `statefulPlainProviderAllowlist` (o se registra). La lista final es `profileScopedProviders` (más `userSpecificProviders`); `logout_cleanup.dart` la invalida entera. Las credenciales virtuales guardadas (`virtual_card_cache_*`) se purgan en cada cambio de perfil, logout y arranque sucio, y la credencial del menor nunca se escribe ni se lee de disco (el guardado se re-comprueba justo antes de escribir: perfil y generación); el widget del sistema de próxima actividad no se escribe mientras se actúa. Las marcas de salud `post_registration.health_none.<userId>.*` de todo usuario que no sea el tutor se purgan al cambiar de perfil, al salir y en el arranque sucio, y todas al cerrar sesión (`clearHealthNoneFlags`). Los cachés de imágenes (`SacCacheManager`, `SacProfileCacheManager` y la caché decodificada) se vacían al salir de un dependiente, en el arranque sucio y al cerrar sesión (`imageCachePurgerProvider`). El descarte del aviso de cumpleaños no escribe en disco mientras se actúa, y los temporales de compartir la credencial se borran tras compartir (`credential_share_files.dart`). `familyPromptSuppressedProvider` se reinicia al cerrar sesión. Un 403 en el reintento tras refrescar el token llega a `ActingErrorInterceptor` igual que cualquier otro.

**Regla para todo provider nuevo que guarde datos de UN perfil**: regístralo en `lib/core/providers/profile_scope_registry.dart` (`profileScopedKeepAliveEntries` si usa `keepAlive()`, `profileScopedStateEntries` si es un provider de estado sin `autoDispose`). Es lo que lo vacía en cada cambio de perfil y en el logout (`logout_cleanup.dart` invalida la lista entera; pasar de cuenta a adolescente o a dispositivo siempre pasa por logout y login). Sin eso, los datos de un perfil se ven en el siguiente. Ejemplos de la Fase 3c: `createdMinorUserIdsProvider` y `uploadedFormMinorUserIdsProvider` (ids de menores que el director registró o cuya ficha subió en esta sesión, para el aviso de cuatro ojos) están en `profileScopedStateEntries`; el test `profile_scope_registry_test.dart` falla si se olvida uno. Cubierto de extremo a extremo por `router_cross_mode_test.dart` (las conmutaciones cuenta, adolescente, dispositivo y actuar por logout y login no dejan datos en caché).

### Modos de sesión (Fase 3)

La app puede estar en cinco modos. El servidor decide cuál es: `GET /auth/me` devuelve `principal.kind` (`PrincipalKind.parse`, `lib/features/auth/domain/entities/principal_info.dart`) y `UserEntity.mode` (`AccountMode`) lo deriva. Nunca se deduce de un claim del JWT ni de la edad calculada en el cliente. Un `kind` desconocido es `AccountMode.restricted` (falla cerrado: solo «Cerrar sesión», analítica anónima, jamás adulto) y `age_unknown_user` es `profileIncomplete`.

| Modo | `principal.kind` | `AccountMode` | Quién es |
| --- | --- | --- | --- |
| Cuenta | `user` | `adult` | Adulto o tutor en su propio perfil. Un principal ausente (servidor anterior a la Fase 3) también cuenta como adulto |
| Adolescente supervisado | `supervised_user` | `teenPending` (sin tutor verificado, `supervision.status = pending_guardian`) o `teenSupervised` (`active`). Si el estado no se pudo leer, cuenta como pendiente | Menor de 13 a 17 con cuenta propia |
| Dispositivo vinculado | `linked_device` | `linkedDevice` | Teléfono de un menor de 13, sin cuenta, enlazado por QR. UNA sola app: vive en `_MainShell` con las rutas de los adultos (`/home/*`, `/class/:id`, módulo, `/activity/:id`, `/notifications`, el catálogo de especialidades con sus pantallas `/honor/...`, `/home/achievements` y la carga por certificado `/certificate-import...`) y las mismas pestañas (Inicio, Clases, Actividades, Perfil; Coordinación y Supervisión no aparecen porque `!canOpen`; el filtro de pestañas del teléfono no mira el catálogo de pantallas del rol del menor). No hay cáscara, pestañas ni pantallas propias: solo las compuertas, la franja «Sin conexión» dentro de `_MainShell` y, en `RouteNames.device*`, la vinculación y las dos pantallas de bloqueo (términos pendientes, registro incompleto). Lista blanca de rutas de adultos en `device_route_policy.dart` (todo lo demás vuelve a `/home/dashboard`); `routeAccessProvider` (`core/config/route_access.dart`) es la única compuerta: `canOpen(path)` usa esa misma lista y los getters (`canEnrollClass`, `canManageActivities`, `canRsvp`, `canSeeAttendees`, `canSwitchClubContext`, `canEditProfile`, `canSeeMedicalInfo`, `canProposeInstructor`, `canManageNotificationPreferences`, `hasAccountSecurity`, `canUseAccountTools`, `canReportProblem`) ocultan lo que el principal no alcanza (alcances `self:read`, `honors:write` solo del propio menor, `evidence:*`, `achievements:read` (`/achievements`, `/me`, `/categories`; no `/:id`), `certificates:import` (`/certificate-bulk-imports*` y la lista de `/certificate-import-institutional-requests`), `push:register`, `agenda:read`, `credential:read`; el resto da 403 `PRINCIPAL_SCOPE_DENIED`; proponer instructor pide `member:write` y se oculta con `canProposeInstructor`). `/auth/me` trae los permisos reales del rol del menor: no bastan para decidir, pregunta siempre a `routeAccess`. Perfil y Ajustes son los de los adultos (con especialidades, logros y carga por certificado) sin edición, ficha médica, notificaciones, seguridad, «Mis datos», cambio de club, directiva ni «Reportar un problema»; en Ajustes «Cerrar sesión» pasa a «Desvincular este teléfono» (con «Este teléfono: {nombre}»). El Inicio es `DashboardView` sin «Desvincular» (vive en Ajustes). Una pantalla de adultos que se reutilice en el teléfono pregunta a `routeAccess`; no compara `isLinkedDevice` |
| Tutor actuando | `guardian_acting` | `adult` (el JWT es el del tutor) | Tutor con `X-Acting-For` sobre un menor (ver «Actuar por») |
| Adulto liberado (Fase 4) | `released_user` | `released` | Persona que cumplió la mayoría de edad y aún no reclamó su cuenta. Solo `/release` (pendiente) o `/release/frozen`; ver «Liberación por mayoría de edad». Una app anterior a la Fase 4 lee este `kind` como desconocido y falla cerrado (`restricted`) |

- **`SessionMode` es otra cosa** (`lib/core/auth/session_mode.dart`): solo `account | device`. Es una bandeja de arranque, NO identidad ni permiso. Se guarda en el almacenamiento seguro bajo `session_mode` (`AppConstants.sessionModeKey`) y solo se escribe el valor `device` (el modo cuenta es la ausencia de la clave). Existe para elegir la cáscara en el arranque en frío antes de que `/auth/me` responda y para no inicializar la analítica. `AuthNotifier._reconcileSessionMode` la reescribe con lo que dice el servidor (`linked_device` la pone en `device`; cualquier otro principal la borra; bandera `device` sin principal = principal desconocido, restringido). `sessionModeProvider` es la copia en memoria; se reinicia al cerrar sesión.
- **Un teléfono vinculado nunca manda `X-Acting-For`** (`AuthInterceptor.isDeviceSession`) y, si su refresh muere (`AUTH_DEVICE_REVOKED` o `AUTH_DEVICE_SESSION_EXPIRED`), vuelve a la pantalla de vinculación en lugar del login.
- **`PRINCIPAL_SCOPE_DENIED`** (403 de un adolescente o de un dispositivo en una ruta fuera de su alcance) no es un error de esa acción: `PrincipalScopeInterceptor` refresca `/auth/me` porque casi siempre el modo cambió en el servidor. No sale de actuar.
- **Regla**: toda pantalla o ruta nueva decide qué hace en cada modo antes de existir. El router descarta lo que el modo no permite (y `acting_route_policy.dart` lo que no se permite al actuar); el servidor sigue siendo la autoridad (403).

### Modo de ingreso (`onboarding_mode`)

El servidor decide cómo ingresa una cuenta y lo publica en el login, en `GET /auth/me` y en el estado del post-registro. `OnboardingMode` (`features/auth/domain/entities/onboarding_mode.dart`, en `UserEntity.onboardingMode`) NO es `AccountMode` (tipo de principal): la app lo lee y nunca lo calcula con roles ni clubes. Ausente o desconocido es `club` (servidor anterior al campo).

| Valor | Quién es | Post-registro |
| --- | --- | --- |
| `club` | Flujo normal de club | 3 pasos |
| `club_exempt` | Cuenta sin club por diseño (pastor, coordinación, supervisión territorial) | 2 pasos: foto e información personal; sin selección de club |
| `panel_only` | Cuenta que solo usa el panel web | Nunca lo completa |

- **`userNeedsPostRegistration`** (`authorization_utils.dart`): `AccountMode.profileIncomplete` o (modo distinto de `panel_only` y `!postRegisterComplete`). Ya no hay exenciones por rol (pastor/coordinador): `club_exempt` hace los 2 pasos.
- **Flujo de 2 pasos** (`post_registration_shell.dart`): el total sale de `_totalStepsFor(user)`. Tras el paso 2 se vuelve a leer `/auth/me`; si el servidor ya marcó el post-registro completo, la app lo marca y va a home; si no, avisa y se queda.
- **Pantalla de solo panel** (`PanelOnlyAccountView`, `RouteNames.panelOnlyAccount` = `/account/panel-only`): explica que la función de la cuenta está en el panel web. Acciones: «Mi familia» (solo si `isGuardianAccount`), «Comprobar de nuevo» (`refreshAuthorization(minInterval: Duration.zero)`; si el modo cambió, el router la saca de ahí) y «Cerrar sesión». Sin atrás (`PopScope`).
- **Compuerta de rutas** (`panel_only_route_policy.dart`, `panelOnlyRouteRedirect`): solo para `panel_only` en el adulto normal (`isPanelOnlyAccount`: sin `actingFor` y `AccountMode.adult`). Lista blanca: `/account/panel-only`, `/access-denied` y, para un tutor, todo `/family`. Todo lo demás va a la pantalla; quien no es de solo panel y la abre va a su inicio. Es también el inicio de la cuenta (`accountHomeFor(..., panelOnly:)`) y el filtro de destinos diferidos (`isPendingNavigationAllowed`).
- **Posición en el redirect de `router.dart`**: arranque/bootstrap, liberación, legal, vinculación y splash, adulto/dispositivo/adolescente (`supervisedRouteRedirect`), «actuar por» (`isBlockedWhileActing`), **compuerta de solo panel**, post-registro, pastor/coordinador sin club y, ÚLTIMO, el guard por catálogo. Las compuertas por modo de sesión ganan. `/account/panel-only` está en `acting_route_policy.dart`.
- **Excepción del tutor**: una cuenta `panel_only` con dependientes conserva `/family`. Al entrar a un dependiente la sesión es la del menor (modo `club`, `actingFor` puesto) y la compuerta no aplica; al salir el router devuelve al tutor a la pantalla, no a un inicio de club.
- **Caché sin red**: `AuthNotifier._cacheUser` guarda el modo en SharedPreferences (`AppConstants.cachedOnboardingMode`, `cached_onboarding_mode`, sin PII) junto a `cached_post_register_complete`, y `AuthNotifier.build` lo restaura (ausente o desconocido = `club`). Nunca se escribe mientras se actúa, y se borra donde se borra la bandera (cerrar sesión, sesión expirada, borrar cuenta, reinicio total y `_clearAllPersistentData`).

### Política de analítica por modo

`AnalyticsPolicy.apply` (`lib/core/analytics/analytics_policy.dart`) se ejecuta con cada usuario cargado. Falla cerrado:

- **Adulto**: se identifica en PostHog solo si `/auth/me.analytics_anonymous == false` explícito (`UserEntity.canIdentifyInAnalytics`: además `principal.kind == user` y modo `adult`). Campo ausente o desconocido = anónimo.
- **Adolescente supervisado, cuenta sin fecha de nacimiento o restringida**: NUNCA se identifica; se permiten eventos anónimos. Si el teléfono ya había identificado a otra persona, se hace `reset()` para no atar los eventos del menor a la identidad anterior.
- **Teléfono vinculado**: PostHog se desactiva por completo (`disableForDevice`: ni identify, ni eventos, ni pantallas). En un arranque en frío con `session_mode = device`, `main()` llama `blockAnalyticsForDevice()` ANTES de `setupPosthog()`, así que PostHog ni se inicializa. FCM sí. Si el teléfono deja de ser dispositivo (login de cuenta tras desvincular) se reactiva (`enableAfterDevice`).
- **Tutor actuando**: la política no hace nada (`acting` → return): no se identifica al menor ni se toca la identidad del tutor.
- Un provider o servicio nuevo que envíe eventos a terceros (PostHog, Sentry con usuario) debe pasar por esta política; no identifiques a nadie con `UserEntity.id` por tu cuenta.

### Push tocado: ruta por modo (`lib/core/notifications/`)

`PushNotificationService._handleNotificationTap` decide por modo; el payload nunca elige la ruta ni el perfil.

- **Dispositivo vinculado** (`sessionModeProvider == device`): `deviceRouteForPush` (`device_push_route.dart`) ignora `dependent_user_id`; abre `/class/<id>` o `/activity/<id>` (las pantallas de clase y de actividad de los adultos) y cualquier otra cosa cae en la bandeja de notificaciones de los adultos (`/notifications`).
- **Push de familia** (`family_push_route.dart`): `familyPushKindOf` acepta DOS vocabularios porque el backend manda `data.type` = `dependent_security`, `dependent_evidence_uploaded`, `dependent_age_milestone`, `teen_guardian_reminder` y `teen_guardian_linked`, mientras que `family:security`, `family:evidence_uploaded`, `family:age_nudge` y `family:teen_reminder` son el `source` de la notificación (también se leen de `data.source`). `familyPushTarget` resuelve el destino por `principal.kind`:
  - Tutor (`user` o `guardian_acting`, modo adulto): el detalle del menor `/family/{uuid}` (donde está «Acceso»; el id solo se interpola en la ruta si es un UUID, si no `/family`); si se actúa por un menor se sale de actuar primero. El aviso al adolescente (`teen_guardian_*`) lleva a la bandeja.
  - Adolescente supervisado: `teenSupervised` abre la bandeja de avisos (jamás `/family`); `teenPending` abre su pantalla de estado (`teenPendingHome`).
  - Dispositivo, cuenta sin edad, principal desconocido o sin sesión: nada.
- **Cambio de perfil por un push de un menor** (`DependentPushTapHandler`): el diálogo «¿cambiar a su perfil?» solo se ofrece a quien puede actuar (`mayConfirmProfileSwitch`: `user` o `guardian_acting`). Adolescentes, dispositivos y cuentas restringidas ignoran `dependent_user_id`.
- **Arranque en frío**: si el router aún está en `splash`, el destino se guarda en `pendingNavigationProvider` y se entrega cuando la sesión está lista, solo si la política del modo lo permite.

### Liberación por mayoría de edad (Fase 4, `lib/features/majority_release/`)

Al cumplir la mayoría de edad la persona deja de estar bajo sus tutores (el servidor revoca todas las tutorías). Con `family_features.majority_release` apagado la app no muestra nada de esto (FP4-67). Pendiente de aprobación legal: los textos de aviso, aceptación y pausa (`release.*`, `adult_claim.*`).

- **Principal y modo**: `principal.kind == released_user` -> `AccountMode.released`; `principal.release` (`ReleaseInfo`: `status` pending|frozen, `needsAcceptance`, `needsEmail`, `deadlineAt`, `frozenAt`) es de solo lectura. Nunca se identifica en analítica (`canIdentifyInAnalytics` exige `user`) hasta que completa. `authorizationChanged` compara también principal y modo para que `refreshAuthorization` republique al completar.
- **Compuerta del router** (`release_route_policy.dart`): va justo después de la de arranque y ANTES de la legal (`userNeedsLegalAcceptance` es falso para este modo). Pendiente: lista blanca `{/release, /access-denied}`; congelado: `{/release/frozen, /release, /access-denied}` (aceptar descongela). Quien no está liberado no abre ninguna. `/adult-claim` es pública. Al actuar por un menor `/release*` y `/adult-claim` se bloquean.
- **R6 (nunca se borra solo)**: congelado NO es «se borrará»: no hay fecha de purga, la app no muestra ninguna y ningún texto promete un borrado (`translation_parity_test` lo vigila). Congelado no bloquea el login; aceptar y agregar el correo (si falta) lo descongela sin plazo. Siempre se ofrece exportar datos y borrar la cuenta (los flujos de Ajustes).
- **Flujo `/release`** (`ReleaseView`): es la MISMA compuerta legal adulta (`LegalAcceptanceView`, aceptación por `LegalAcceptanceNotifier`) con sus puntos de extensión: `header` (`ReleaseIntro`: plazo o aviso de pausa), `beforeConsent` (`ReleaseEmailStep`, solo si `needsEmail`: `POST /users/me/release/email`, basta sin verificar), `showConsent` (false si `needsAcceptance` es falso: queda solo el correo), `accountActions` (`ReleaseAccountActions`: exportar, borrar, cerrar sesión) y `onAccepted` (`refreshAuthorization(minInterval: Duration.zero)`). El servidor decide si completó; la app no lo deduce. `/release/frozen` es un alias de la misma pantalla (con el aviso de pausa). `/users/me/release` está en `actingForSkipPrefixes`.
- **Sin credenciales**: el login ofrece «Reclama tu cuenta» (`/adult-claim`, pública): código de acceso + correo + contraseña (`POST /auth/adult-claim/redeem`, sin tokens) y lleva al login con el correo escrito. El ex tutor (`/family/released`, historial colapsado en Mi familia) y el director (ficha del miembro con `release_status = pending` y `club_members:approve`) generan el código; se muestra UNA vez.
- **Aviso al adolescente**: `MajorityNoticeSlot` (perfil y pantalla de estado del adolescente pendiente) con `supervision.majority_date`. Push: `family_push_route.dart` lee `majority_notice|released|reminder|frozen|handover` (la persona va a `/release` o `/release/frozen`; el tutor a `/family` o `/family/released`).
- **Providers**: todos `autoDispose` (`releaseControllerProvider`, `adultClaimControllerProvider`, `guardianReleasedHistoryProvider`, `releaseInfoProvider` derivado); ninguno entra en `profile_scope_registry.dart`.

### Push: FID (Firebase Installation ID)

- **Qué se envía**: desde `firebase_messaging` 17 la app NO manda el token FCM legacy sino el FID: `POST /users/me/fcm-tokens` con `{ token: <fid>, kind: 'fid' }`. El FID llega por `onRegistered` tras `register()` (se re-emite en cada `initialize()`). Se guarda en `flutter_secure_storage` en `fcm_registered_token` / `fcm_registered_token_id`, y el tipo en `fcm_registered_kind` (ausente = `token`, instalación anterior a la migración). Si había un token legacy guardado, tras registrar el FID se borra su fila (`DELETE` por id, o por valor si no hay id).
- **Costura**: `FcmRegistrar` (`lib/core/notifications/fcm_registrar.dart`, `fcmRegistrarProvider`) envuelve `register/unregister/onRegistered/onUnregistered/getAPNSToken`. Los listeners de mensajes siguen en `FirebaseMessaging`. Los tests inyectan un registrar falso (`push_notification_service_fid_test.dart`).
- **Logout / borrar cuenta**: `unregisterToken` mantiene el `DELETE` al backend y además llama `unregister()` (best-effort, 3 s de tope, nunca bloquea). `clearLocalRegistration` usa `unregister()` en lugar de `deleteToken()`.
- **Modos**: sin cambios. No se registra mientras se actúa por un dependiente (también lo comprueba el servicio); un teléfono vinculado se registra de inmediato.
- **iOS**: `ios/Runner/Info.plist` lleva `FirebaseMessagingInstallationIdEnabled = true`. Con esa clave el `getToken()` legacy falla, así que no lo uses. El FID en iOS SIGUE necesitando el token APNs: se conserva la espera de `getAPNSToken()` y en el simulador (o sin APNs) se degrada en silencio.

### Mi familia (`lib/features/family/`)

Feature `data/domain/presentation` con 7 use cases (`list_dependents`, `get_dependent_detail`, `create_dependent`, `issue_link_code`, `redeem_link_code`, `revoke_guardianship`, `get_deletion_impact`). Los providers de la feature no usan `keepAlive`.

| Ruta | Vista |
| --- | --- |
| `/family` (`RouteNames.family`) | `FamilyView`: lista de menores, cupo (`canAddMore`) y accionables (`actable`) |
| `/family/add` | `AddDependentView` (paso 0) |
| `/family/link` | `RedeemLinkCodeView`: canjear código de segundo tutor |
| `/family/:dependentId` | `DependentDetailView`: tutores, consentimiento, código de invitación, salir/revocar |

Entrada desde el perfil (`FamilyProfileEntry`, oculta al actuar); `FamilyPromptHost` pregunta una sola vez al completar el post-registro. Selector de perfil: `ProfileSwitcherSheet` + `switchToDependent`.

### Alta de un menor

1. **Paso 0** (`AddDependentView`): nombre, fecha de nacimiento, parentesco, declaración bajo protesta y aceptación de Términos/Privacidad EN NOMBRE del menor, con las versiones de `GET /legal/current` que el tutor vio. Los errores del servidor se mapean por `code` (`familyErrorKey`).
2. Al crearlo, la app llama `switchToDependent` y el router lleva al post-registro (pasos 1-3) YA actuando por el menor. El tutor completa el post-registro del menor; no hay paso de representante legal (se eliminó `LegalRepresentativeView`; el endpoint y la tabla se eliminaron en la Fase 4).

### Salida solo como tutor (guardian-only)

`GuardianOnlyExit` (`lib/features/post_registration/presentation/widgets/`): un adulto sin club puede terminar el post-registro como "solo tutor" (`POST .../step-3/guardian-only`). Oculto si se actúa por un menor o si `user.actingFor != null`, y no se muestra en traslado de club. Éxito: marca el post-registro completo, va a home y abre `/family` (suprime una vez `FamilyPromptHost`). `422 POST_REG_GUARDIAN_ONLY_REQUIRES_ADULT` se traduce por `code`.

### Control de edad en el registro

`RegisterView` exige fecha de nacimiento (se envía `YYYY-MM-DD`). La compuerta es neutral y sin reintento: el formulario no bloquea ni avisa al elegir una fecha menor del mínimo, siempre llama a la API y solo el servidor decide (`AUTH_REGISTRATION_AGE_BELOW_MINIMUM`, publicado como `RegistrationAgeBelowMinimum`). Tras el 422 se muestra `_AgeGatePanel` (solo «Volver», sin corregir la fecha) y queda fijo mientras viva la pantalla, con el campo de fecha deshabilitado; el servidor recuerda el correo 24 h y lo rechaza con cualquier fecha. No volver a añadir un filtro local ni un botón para corregir. El aviso de 13 a 17 (`isSupervisedRegistrationAge`, `registration_age_gate.dart`) sigue siendo local. Usa `Localizations.localeOf(context)` (no `context.locale`, que lanza si EasyLocalization no está montado).

### Borrar cuenta con dependientes

`DeleteAccountFlow` consulta `deletionImpactProvider` y muestra `DeleteAccountDependentsDialog` ANTES de pedir la contraseña, con el destino de cada menor (transferido, custodia, congelado). El backend verifica la contraseña antes del `acknowledge_dependents`, así que `409 AUTH_DELETE_DEPENDENTS_ACK_REQUIRED` solo llega con contraseña válida: se vuelve a mostrar la advertencia con la lista fresca y se reintenta (máx. 2) con `acknowledge_dependents: true`. Si el impacto no carga no se bloquea: el servidor decide.

### Push de un menor

El servidor reenvía al tutor los push del menor (`data.dependent_user_id`, título "Ana · ..."). `DependentPushTapHandler` (`lib/core/notifications/`): espera la sesión del tutor, relee `GET /guardianships/me/dependents` (sin `X-Acting-For`) y exige que el menor esté en `actable`; si no, avisa (`family.push.unavailable`) y NO cambia de perfil. Si ya se actúa por ese menor solo navega. Si no, diálogo "Esta notificación es de Ana. ¿Cambiar a su perfil?" y, al aceptar, `switchProfile` con el id de la lista (el id del payload solo se compara, nunca se usa para actuar). En primer plano estos push no suman al contador ni invalidan el inbox del tutor (pertenecen al inbox del menor).

### i18n: paridad de traducciones

`test/core/l10n/translation_parity_test.dart` exige que en, fr y pt-BR tengan exactamente las llaves de es (solo 2 huecos históricos permitidos en `_knownGaps`: no añadir más), sin textos vacíos, mismos placeholders en `family.*`/`errors.*`, y una traducción `errors.<code en minúsculas>` por cada código de Fase 2 (`_phase2ErrorCodes`) y de Fase 4 (`_phase4ErrorCodes`). Al añadir un código de error del backend, agrégalo a esa lista y a los 4 idiomas.

## Supervisión territorial (Unión / División)

Cuarta persona sin club de la app, junto a pastor, coordinación y solo tutor. Feature `lib/features/supervision/` (data/domain/presentation). Detalle funcional en `../docs/features/supervision-territorial.md`.

- **Quién**: cuentas con capacidad `supervision.app_view` (roles de Unión y División). El servidor las ingresa como `club_exempt` (2 pasos de post-registro). La app nunca compara nombres de rol ni manda su territorio como autoridad: cada endpoint recorta por el actor.
- **Predicados** (`authorization_utils.dart`): `canOpenSupervision(user)` y `isSupervisorWithoutClub(user)` (sin `actingFor`, con autorización y sin clubes visibles).
- **Inicio y pestañas**: sin club, `DashboardView` dibuja `SupervisionHubView` (antes que coordinación y pastor) y las pestañas son Supervisión + Perfil (+ Coordinación si también tiene `coordination.hub_view`). Todo inicio sin club (supervisión, coordinación y pastor) abre con `ClubLessHomeHeader` (`features/dashboard/presentation/widgets/`): el `WelcomeHeader` del dashboard (saludo por hora, nombre, foto, campana) más una línea de contexto y el título de la sección; en supervisión la línea es `authorization.territory.name` (de `/auth/me`; si falta, «Unión»/«División»). Con club visible, la persona es la de club y «Supervisión» es una pestaña extra (rama 5 del shell, `/supervision`).
- **Lista blanca** (`lib/core/config/supervision_route_access.dart`, `isSupervisionAllowedPath`): inicio, perfil, ficha médica, bandeja de avisos, `/access-denied`, todo `/supervision` y todo `/family`. `clubLessRouteRedirect` evalúa primero la rama de supervisión; el guard por catálogo va al final.
- **Botones hacia una ruta**: un botón de una pantalla que también ve una cuenta sin club (el perfil) pregunta `ref.watch(canReachRouteProvider(ruta))` (`lib/core/config/route_reach.dart`: teléfono vinculado + `clubLessRouteRedirect`) y se oculta si es `false`; si no, el router devuelve al inicio sin explicación.
- **Territorio sin configurar** (`territory.level == 'unconfigured'`): el hub muestra solo «Territorio sin configurar» con «Comprobar de nuevo» (`refreshAuthorization`); no pide conteos ni muestra funciones. Cualquier ruta bajo `/supervision/` vuelve al hub (`unconfiguredSupervisionRedirect`, justo antes del guard por catálogo): algunas capacidades dependen solo del rol y sin esto un enlace profundo abriría una cola vacía.
- **Conteos del hub**: un solo `GET /supervision/pending-counts`; `null` significa «sin esa función», nunca 0. Se invalidan tras cada decisión, al refrescar y al volver al frente.

| Función | Ruta | Capacidad | Notas |
| --- | --- | --- | --- |
| Inscripciones de club | `/supervision/enrollments` | `club_enrollments.validate` | Aprobar / rechazar |
| Carpetas anuales | `/supervision/folders`, `/folders/:folderId`, `/folders/:folderId/sections/:sectionId` | `folders.evaluate` (+ `folders.confirm_union` solo Unión) | División evalúa con puntos; solo Unión rechaza. La sección es pantalla propia (evidencias, notas y acción fija) |
| Traslados | `/supervision/requests` | `requests.review_territory` | Las solicitudes de cargo están ocultas: ningún cliente las crea (los endpoints siguen en el servidor) |
| Operación | `/supervision/operations` | `analytics.operations_dashboard` | Baja de nivel con `?union_id=` / `?local_field_id=` en la misma ruta |
| Clubes | `/supervision/clubs`, `/clubs/:clubId` | `clubs.view_territory` | Solo lectura |
| Informes mensuales | `/supervision/reports` | `reports.view_territory` | Cumplimiento por club y PDF; el id del informe es UUID (`String`) |
| Progreso anual | `/supervision/annual-progress` | `annual_progress.view_territory` | División → unión → campo local por query; los niveles leen `GET /annual-rankings/territory-summary` (clubes, configurado y «N con Oro o más», que solo se muestra si el servidor lo calculó: `null` nunca se lee como 0; con 404 vuelve a los catálogos); medalla por club; nunca «ranking» ni posiciones |
| Camporee de unión: aprobaciones | `/supervision/union-camporees`, `/:camporeeId/approvals` | `union_camporees.approve_registrations` | Solo Unión. La fila del hub sigue esta capacidad (es la de la lista) |
| Camporee de unión: pedidos e insumos | `/supervision/union-camporees/:camporeeId/orders` | `camporee_orders.configure_offering` (+ `camporee_supplies.configure` para insumos) | Solo Unión |

- **Patrones de la feature**: acciones solo si la capacidad está y el elemento sigue pendiente; errores de una acción DENTRO de la hoja (el snackbar queda detrás del modal); éxito = `SacSnackBar` + cerrar; listas con `SupervisionLoadMoreFooter`; columna máxima de 640 (`kSupervisionMaxContentWidth`, `SupervisionScroll`); listas en `SacGroupedSection` con algo a la izquierda (`SacListRowIcon` con `SacTone`, logo del tipo de club, avatar o medalla); filtros con `SupervisionSegmentedControl` (conteos solo si la API los da); resumen arriba con `SupervisionSummaryBox`; estados con `SupervisionStatusChip` (ícono + texto); en hojas de decisión la acción principal arriba y rechazar abajo en rojo (`SupervisionStackedActions`); aprobar no pide un segundo diálogo, rechazar sí pide motivo; formato de números y fechas en `supervision_format.dart`.
- **Escrituras**: devuelven `SupervisionActionResult` (`presentation/providers/supervision_action_result.dart`); la vista elige el texto por `errorCode` y cae al mensaje del servidor.
- **Providers**: todos `autoDispose`, ninguno en `profile_scope_registry.dart`. Nada de `ref.keepAlive()` en la feature (usar `ref.keepAliveDuring`) ni `e.toString()` en `presentation/` (candados `profile_scope_registry_test` y `semantic_states_ratchet_test`).
- **Se queda en el panel web**: catálogo de productos y tallas, cerrar o reabrir la inscripción de clubes de un camporee, planes y reportes de insumos, y toda la configuración que no aparece en la tabla.

## CI y deployment

- GitHub Actions (`.github/workflows/ci.yml`) en push/PR a `development`, `preproduction` y `main`: `dart format` + `flutter analyze`, `flutter test` repartido en 3 shards y build Android (APK; AAB firmado y ofuscado cuando existen los secrets del keystore, con símbolos subidos a Sentry). Los jobs corren en paralelo. En un PR el APK solo se construye si cambian `android/`, `ios/`, `pubspec.yaml`/`pubspec.lock` o el workflow; en push a las ramas largas siempre. Un push nuevo al mismo PR cancela la corrida anterior. Gradle se cachea entre corridas.
- Firma Android: `android/KEYSTORE.md`.
- Publicación en tiendas: pendiente de cuentas (`docs/store-release-checklist.md`, `docs/store-data-safety.md`). No hay Fastlane en el repo.
- Flujo de ramas: `development` → `preproduction` (QA) → `main`.

## Documentación

- Adaptador para agentes: `AGENTS.md`
- Sistema de diseño: `DESIGN-SYSTEM.md`
- Docs del workspace: `../docs/` (API, base de datos, features)
