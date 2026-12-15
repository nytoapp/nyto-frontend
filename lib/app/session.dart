import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/auth/auth_repository.dart';
import 'package:nyto_app/core/auth/auth_user.dart';
import 'package:nyto_app/core/kyc/kyc_session.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/core/realtime/chat_socket.dart';

/// Whether this install has a real, server-backed session.
///
/// There is no debug or offline shortcut: a session exists only when the
/// backend issued tokens for it.
class NytoSession {
  NytoSession._();

  /// True when tokens are present and the backend has not rejected them.
  ///
  /// Being offline is not treated as signed out — the stored refresh token is
  /// still valid, so the user stays in and requests recover once connectivity
  /// returns.
  static Future<bool> hasSession() async {
    if (!await apiClient.hasSession()) return false;

    try {
      return await authRepository.currentUser() != null;
    } on ApiException {
      return true;
    } catch (_) {
      return true;
    }
  }

  static Future<AuthUser?> currentUser() async {
    try {
      return await authRepository.currentUser();
    } catch (_) {
      return null;
    }
  }

  /// Ends the session on the server and forgets everything this phone kept
  /// for the account: tokens, the live chat connection, KYC progress and the
  /// saved name. The next person to sign in starts from a clean slate.
  static Future<void> signOut() async {
    ChatSocket.disconnect();
    await authRepository.signOut();
    await Future.wait([KycSession.clear(), ProfileName.clearLocal()]);
  }
}
