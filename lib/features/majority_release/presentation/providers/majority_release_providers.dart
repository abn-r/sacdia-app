import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/keep_alive_during.dart';
import '../../../../providers/dio_provider.dart';
import '../../../auth/domain/entities/principal_info.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/majority_release_remote_data_source.dart';
import '../../data/repositories/majority_release_repository_impl.dart';
import '../../domain/entities/released_entry.dart';
import '../../domain/repositories/majority_release_repository.dart';
import '../majority_release_error_messages.dart';

// ── Infraestructura ──────────────────────────────────────────────────────────

final majorityReleaseRemoteDataSourceProvider =
    Provider<MajorityReleaseRemoteDataSource>((ref) {
  return MajorityReleaseRemoteDataSourceImpl(
    dio: ref.read(dioProvider),
    baseUrl: ref.read(apiBaseUrlProvider),
  );
});

final majorityReleaseRepositoryProvider =
    Provider<MajorityReleaseRepository>((ref) {
  return MajorityReleaseRepositoryImpl(
    remoteDataSource: ref.read(majorityReleaseRemoteDataSourceProvider),
  );
});

// ── Datos derivados ──────────────────────────────────────────────────────────

/// `principal.release` de la sesión (derivado de `/auth/me`; sin estado propio).
/// Nulo si la persona no está liberada.
final releaseInfoProvider = Provider.autoDispose<ReleaseInfo?>((ref) {
  return ref.watch(authNotifierProvider.select((v) => v.value?.release));
});

/// Historial de personas liberadas del ex tutor. Solo se pide al abrir la
/// pantalla (oculto por defecto en Mi familia).
final guardianReleasedHistoryProvider =
    FutureProvider.autoDispose<List<ReleasedEntry>>((ref) async {
  final result =
      await ref.read(majorityReleaseRepositoryProvider).getReleasedHistory();
  return result.fold((failure) => throw failure, (entries) => entries);
});

// ── Controlador del flujo /release ───────────────────────────────────────────

/// Estado del paso de correo de la pantalla de liberación. La aceptación de
/// Términos y Privacidad NO vive aquí: es la de la compuerta legal adulta
/// (`LegalAcceptanceNotifier`).
class ReleaseActionState {
  /// Hay un alta de correo en vuelo.
  final bool addingEmail;

  /// Mensaje traducido del último fallo del correo (inline, p. ej. 409).
  final String? emailError;

  /// El correo se agregó en esta pantalla: muestra la pista de verificación.
  final bool emailAdded;

  const ReleaseActionState({
    this.addingEmail = false,
    this.emailError,
    this.emailAdded = false,
  });

  ReleaseActionState copyWith({
    bool? addingEmail,
    String? Function()? emailError,
    bool? emailAdded,
  }) =>
      ReleaseActionState(
        addingEmail: addingEmail ?? this.addingEmail,
        emailError: emailError != null ? emailError() : this.emailError,
        emailAdded: emailAdded ?? this.emailAdded,
      );
}

/// Acción de `/release` que no tiene equivalente adulto: agregar el correo.
///
/// Espera red y luego toca `ref`/`state`, así que va dentro de
/// `ref.keepAliveDuring` (Riverpod 3: si nadie observa el provider durante el
/// `await`, se desecharía y el siguiente uso lanzaría).
///
/// Al terminar se relee `/auth/me` (`refreshAuthorization`): el servidor decide
/// si la persona ya completó (acepta Y tiene correo) y el router la saca de
/// aquí; la app nunca lo deduce.
class ReleaseController extends Notifier<ReleaseActionState> {
  @override
  ReleaseActionState build() => const ReleaseActionState();

  /// Agrega el [email] (sin verificar basta). Los errores quedan en
  /// [ReleaseActionState.emailError], ya traducidos por `code`.
  Future<bool> addEmail(String email) => ref.keepAliveDuring(() async {
        state = state.copyWith(addingEmail: true, emailError: () => null);
        final result =
            await ref.read(majorityReleaseRepositoryProvider).addEmail(email);
        return result.fold(
          (failure) {
            if (isStaleReleaseState(failure)) {
              // El servidor ya lo tiene: se vuelve a leer y se sigue.
              state = state.copyWith(addingEmail: false);
              _resync();
              return false;
            }
            state = state.copyWith(
              addingEmail: false,
              emailError: () => majorityReleaseErrorMessage(failure),
            );
            return false;
          },
          (_) {
            state = state.copyWith(addingEmail: false, emailAdded: true);
            _resync();
            return true;
          },
        );
      });

  void _resync() {
    ref
        .read(authNotifierProvider.notifier)
        .refreshAuthorization(minInterval: Duration.zero)
        .ignore();
  }
}

final releaseControllerProvider =
    NotifierProvider.autoDispose<ReleaseController, ReleaseActionState>(
  ReleaseController.new,
);

// ── Canje del código de acceso (público) ─────────────────────────────────────

/// Estado del canje: en vuelo, error ya traducido o éxito.
class AdultClaimState {
  final bool submitting;
  final String? error;
  final bool success;

  const AdultClaimState({
    this.submitting = false,
    this.error,
    this.success = false,
  });
}

class AdultClaimController extends Notifier<AdultClaimState> {
  @override
  AdultClaimState build() => const AdultClaimState();

  /// Canjea [code] con [email] y [password]. Éxito = credenciales creadas (sin
  /// sesión): la vista lleva al login con el correo ya escrito.
  Future<bool> redeem({
    required String code,
    required String email,
    required String password,
  }) =>
      ref.keepAliveDuring(() async {
        state = const AdultClaimState(submitting: true);
        final result =
            await ref.read(majorityReleaseRepositoryProvider).redeemAdultClaim(
                  code: code,
                  email: email,
                  password: password,
                );
        return result.fold(
          (failure) {
            state = AdultClaimState(
              error: majorityReleaseErrorMessage(failure),
            );
            return false;
          },
          (_) {
            state = const AdultClaimState(success: true);
            return true;
          },
        );
      });
}

final adultClaimControllerProvider =
    NotifierProvider.autoDispose<AdultClaimController, AdultClaimState>(
  AdultClaimController.new,
);
