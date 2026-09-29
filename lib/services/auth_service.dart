import '../models/user_model.dart';
import 'cloudflare_auth_service.dart';

/// Backward-compatible AuthService redirected to Cloudflare Edge Auth
class AuthService {
  final CloudflareAuthService _cfAuth = CloudflareAuthService.instance;

  UserModel? get currentUserModel => _cfAuth.currentUserModel;

  /// Returns user model or null
  dynamic get currentUser => _cfAuth.currentUserModel;

  Future<void> signOut() => _cfAuth.signOut();
}
