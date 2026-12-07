import 'dart:async';

import 'package:app/core/auth/device_identity.dart';
import 'package:app/features/auth/application/pin_controller.dart';
import 'package:app/features/auth/data/backend_auth_repository.dart';
import 'package:app/features/auth/data/secure_token_store.dart';
import 'package:app/features/auth/domain/auth_models.dart';
import 'package:app/features/auth/domain/auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final tokenStoreProvider = Provider<TokenStore>((ref) {
  return SecureTokenStore();
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return BackendAuthRepository(
    deviceIdentity: ref.watch(deviceIdentityServiceProvider),
  );
});

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Riverpod controller managing Keycloak PKCE login, offline-safe single-flight
/// refresh, and pending-sync guarded logout.
class AuthController extends Notifier<AuthState> {
  Future<AuthSession?>? _inFlightRefresh;

  AuthRepository get _authRepository => ref.read(authRepositoryProvider);
  TokenStore get _tokenStore => ref.read(tokenStoreProvider);

  @override
  AuthState build() => const AuthUnauthenticated();

  /// Restores any previously persisted session from secure storage.
  Future<void> restoreSession() async {
    state = const AuthLoading();
    try {
      final stored = await _tokenStore.readSession();
      if (!ref.mounted) return;
      if (stored != null) {
        state = AuthAuthenticated(stored);
      } else {
        state = const AuthUnauthenticated();
      }
    } catch (_) {
      if (!ref.mounted) return;
      state = const AuthUnauthenticated();
    }
  }

  /// Launches Keycloak PKCE login and persists the resulting session.
  Future<AuthSession?> login() async {
    state = const AuthLoading();
    try {
      final session = await _authRepository.loginWithPkce();
      await _tokenStore.writeSession(session);
      if (!ref.mounted) return session;
      state = AuthAuthenticated(session);
      return session;
    } on AuthFailure catch (failure) {
      if (!ref.mounted) return null;
      state = AuthUnauthenticated(lastFailure: failure);
      return null;
    } catch (_) {
      if (!ref.mounted) return null;
      state = const AuthUnauthenticated(
        lastFailure: ServerFailure(
          'ไม่สามารถบันทึกข้อมูลการเข้าสู่ระบบได้ กรุณาลองใหม่อีกครั้ง',
        ),
      );
      return null;
    }
  }

  /// Native username/password login via Go Backend BFF (atomically registers
  /// single-device session on the server).
  Future<AuthSession?> loginWithPassword({
    required String username,
    required String password,
  }) async {
    state = const AuthLoading();
    try {
      final session = await _authRepository.loginWithPassword(
        username: username,
        password: password,
      );
      await _tokenStore.writeSession(session);
      if (!ref.mounted) return session;
      state = AuthAuthenticated(session);
      return session;
    } on AuthFailure catch (failure) {
      if (!ref.mounted) return null;
      state = AuthUnauthenticated(lastFailure: failure);
      return null;
    } catch (_) {
      if (!ref.mounted) return null;
      state = const AuthUnauthenticated(
        lastFailure: ServerFailure(
          'ไม่สามารถบันทึกข้อมูลการเข้าสู่ระบบได้ กรุณาลองใหม่อีกครั้ง',
        ),
      );
      return null;
    }
  }

  /// Single-flight token refresh shared across concurrent 401 callers.
  ///
  /// CRITICAL offline rule:
  /// - [NetworkOfflineFailure] and [ServerFailure] MUST NOT log out the user
  ///   or clear tokens so field staff can continue recording meters offline.
  /// - [InvalidGrantFailure] clears tokens and PIN and transitions to
  ///   [AuthUnauthenticated].
  Future<AuthSession?> refreshSessionSingleFlight() {
    final existing = _inFlightRefresh;
    if (existing != null) {
      return existing;
    }

    final future = _performRefresh();
    _inFlightRefresh = future;
    future.whenComplete(() {
      if (identical(_inFlightRefresh, future)) {
        _inFlightRefresh = null;
      }
    });
    return future;
  }

  Future<AuthSession?> _performRefresh() async {
    final currentSession = switch (state) {
      AuthAuthenticated(:final session) => session,
      _ => await _tokenStore.readSession(),
    };

    if (!ref.mounted) return null;
    if (currentSession == null || currentSession.refreshToken.isEmpty) {
      state = const AuthUnauthenticated();
      return null;
    }

    try {
      final refreshed =
          await _authRepository.refreshSession(currentSession.refreshToken);
      try {
        await _tokenStore.writeSession(refreshed);
      } catch (_) {
        // Keep refreshed session in memory even if Keystore write fails.
      }
      if (!ref.mounted) return refreshed;
      state = AuthAuthenticated(refreshed);
      return refreshed;
    } on NetworkOfflineFailure {
      // Keep AuthAuthenticated intact so offline meter reading continues.
      if (ref.mounted) {
        state = AuthAuthenticated(currentSession);
      }
      return null;
    } on ServerFailure {
      // Transient 5xx / 429 outage: preserve local tokens for offline work.
      if (ref.mounted) {
        state = AuthAuthenticated(currentSession);
      }
      return null;
    } on InvalidGrantFailure catch (failure) {
      await _tokenStore.clearSession();
      await ref.read(pinControllerProvider.notifier).clearPin();
      if (!ref.mounted) return null;
      state = AuthUnauthenticated(lastFailure: failure);
      return null;
    } catch (_) {
      // Unknown unexpected error during refresh: preserve offline session.
      if (ref.mounted) {
        state = AuthAuthenticated(currentSession);
      }
      return null;
    }
  }

  /// Logs out only when there are no pending unsynced meter readings.
  ///
  /// Throws [PendingSyncLogoutBlockedFailure] without clearing tokens if
  /// [hasPendingSync] returns `true`.
  Future<void> logout({
    required Future<bool> Function() hasPendingSync,
  }) async {
    final pending = await hasPendingSync();
    if (pending) {
      throw const PendingSyncLogoutBlockedFailure();
    }

    final idToken = switch (state) {
      AuthAuthenticated(:final session) => session.idToken,
      _ => (await _tokenStore.readSession())?.idToken,
    };

    await _tokenStore.clearSession();
    await ref.read(pinControllerProvider.notifier).clearPin();
    try {
      await _authRepository.logoutRemote(idToken: idToken);
    } on AuthFailure {
      // Local session is already cleared; remote end-session is best-effort.
    } finally {
      state = const AuthUnauthenticated();
    }
  }

  /// Immediate forced logout (used on single-device revocation or 5x wrong PIN).
  /// Clears tokens and PIN while preserving unsynced offline readings in Drift.
  Future<void> forceLogout({required String reason}) async {
    await _tokenStore.clearSession();
    await ref.read(pinControllerProvider.notifier).clearPin();
    if (!ref.mounted) return;
    state = AuthUnauthenticated(lastFailure: InvalidGrantFailure(reason));
  }
}
