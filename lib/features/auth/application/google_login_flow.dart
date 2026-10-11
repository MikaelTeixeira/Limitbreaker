import '../../../shared/data/local_api.dart';
import '../domain/google_login.dart';

/// Resultado de entrar com o Google: rota de destino ou mensagem de erro.
class GoogleLoginResult {
  const GoogleLoginResult.success(String this.route) : error = null;
  const GoogleLoginResult.failure(String this.error) : route = null;
  final String? route;
  final String? error;
}

/// Troca o ID token por uma sessão local e decide o destino.
Future<GoogleLoginResult> loginWithGoogleToken(String idToken) async {
  try {
    final body = await LocalApi.instance.loginWithGoogle(idToken);
    final outcome = GoogleLoginOutcome.fromJson(body);
    return GoogleLoginResult.success(googleLoginRoute(outcome.destination));
  } on LocalApiException catch (error) {
    return GoogleLoginResult.failure(googleLoginErrorMessage(error.code));
  } on Object {
    return GoogleLoginResult.failure(googleLoginErrorMessage(null));
  }
}
