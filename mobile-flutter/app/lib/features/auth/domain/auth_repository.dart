import 'package:app/features/auth/domain/auth_models.dart';

/// Remote authentication contract.
abstract interface class AuthRepository {
  Future<AuthSession> loginWithPkce();

  Future<AuthSession> loginWithPassword({
    required String username,
    required String password,
  });

  Future<AuthSession> refreshSession(String refreshToken);

  Future<void> logoutRemote({String? idToken});
}

/// Local secure persistence contract for [AuthSession].
abstract interface class TokenStore {
  Future<AuthSession?> readSession();

  Future<void> writeSession(AuthSession session);

  Future<void> clearSession();
}
