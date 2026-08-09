import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';
import '../services/storage_service.dart';
import '../services/auth_service.dart';
import '../services/push_notification_service.dart';

// Provides the singleton ApiClient instance
final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient.instance;
});

// Provides the singleton StorageService instance
final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageService.instance;
});

// Provides the AuthService instance, injecting ApiClient and StorageService
final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(apiClientProvider);
  final storage = ref.watch(storageServiceProvider);
  return AuthService(client, storage);
});

// Provides the PushNotificationService instance
final pushNotificationServiceProvider = Provider<PushNotificationService>((ref) {
  final client = ref.watch(apiClientProvider);
  return PushNotificationService(client);
});

// Provides the current user state
class AuthState {
  final bool isAuthenticated;
  final Map<String, dynamic>? user;
  final bool isLoading;

  AuthState({
    this.isAuthenticated = false,
    this.user,
    this.isLoading = true,
  });

  AuthState copyWith({
    bool? isAuthenticated,
    Object? user = _authCopyUnset,
    bool? isLoading,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      user: identical(user, _authCopyUnset)
          ? this.user
          : user as Map<String, dynamic>?,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

const Object _authCopyUnset = Object();

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthService _authService;
  final StorageService _storageService;
  final PushNotificationService _pushNotificationService;

  AuthNotifier(this._authService, this._storageService, this._pushNotificationService) : super(AuthState()) {
    checkAuthStatus();
  }

  Future<void> checkAuthStatus() async {
    state = state.copyWith(isLoading: true);
    final hasToken = await _storageService.hasToken();
    
    if (hasToken) {
      // 1. First, instantly load from local cache for a fast UI update
      final cachedName = await _storageService.getUserName();
      final cachedEmail = await _storageService.getUserEmail();
      final cachedUserId = await _storageService.getUserId();
      
      if (cachedName != null && cachedEmail != null) {
        state = state.copyWith(
          isAuthenticated: true,
          user: {
            'name': cachedName,
            'email': cachedEmail,
            // Carried through so per-user data (downloads) resolves to the same
            // account offline as it does once the profile refresh lands.
            if (cachedUserId != null && cachedUserId.isNotEmpty)
              'id': cachedUserId,
          },
          isLoading: false,
        );
      }
      
      // 2. Try to fetch the latest user object from the server in the background
      final user = await _authService.getCurrentUser();
      if (user != null) {
        state = state.copyWith(
          isAuthenticated: true,
          user: user,
          isLoading: false,
        );
        // Update cache with fresh data
        await _storageService.saveUserInfo(
          name: user['name'] ?? cachedName ?? 'User',
          email: user['email'] ?? cachedEmail ?? '',
          userId: user['id']?.toString(),
        );
        
        // Sync FCM token to backend since user is logged in
        await _pushNotificationService.syncDeviceToken();
        
        return;
      } else if (cachedName == null) {
        // Only force logout if we have NO cached user and the network fetch failed.
        // This prevents aggressive logouts if the server goes down.
        await _authService.logout();
        state = state.copyWith(isAuthenticated: false, user: null, isLoading: false);
      } else {
        // Keep cached session when offline refresh fails
        state = state.copyWith(isLoading: false);
      }
    } else {
      state = state.copyWith(isAuthenticated: false, user: null, isLoading: false);
    }
  }

  Future<AuthResult> login(String email, String password) async {
    state = state.copyWith(isLoading: true);
    final result = await _authService.login(email: email, password: password);
    if (result.success) {
      await checkAuthStatus();
    } else {
      state = state.copyWith(isLoading: false);
    }
    return result;
  }

  Future<AuthResult> register(
    String name,
    String email,
    String password,
    String passwordConfirmation,
  ) async {
    state = state.copyWith(isLoading: true);
    final result = await _authService.register(
      name: name,
      email: email,
      password: password,
      passwordConfirmation: passwordConfirmation,
    );
    // Stay logged out after signup — UI navigates to email OTP
    state = state.copyWith(isAuthenticated: false, user: null, isLoading: false);
    return result;
  }

  Future<AuthResult> verifyEmailOtp(String email, String otp) async {
    state = state.copyWith(isLoading: true);
    final result = await _authService.verifyEmailOtp(email: email, otp: otp);
    state = state.copyWith(isLoading: false);
    return result;
  }

  Future<AuthResult> resendEmailOtp(String email) async {
    state = state.copyWith(isLoading: true);
    final result = await _authService.resendEmailOtp(email: email);
    state = state.copyWith(isLoading: false);
    return result;
  }

  Future<AuthResult> forgotPassword(String email) async {
    state = state.copyWith(isLoading: true);
    final result = await _authService.forgotPassword(email: email);
    state = state.copyWith(isLoading: false);
    return result;
  }

  Future<AuthResult> verifyResetOtp(String email, String otp) async {
    state = state.copyWith(isLoading: true);
    final result = await _authService.verifyResetOtp(email: email, otp: otp);
    state = state.copyWith(isLoading: false);
    return result;
  }

  Future<AuthResult> resetPassword({
    required String email,
    required String otp,
    required String password,
    required String passwordConfirmation,
  }) async {
    state = state.copyWith(isLoading: true);
    final result = await _authService.resetPassword(
      email: email,
      otp: otp,
      password: password,
      passwordConfirmation: passwordConfirmation,
    );
    state = state.copyWith(isLoading: false);
    return result;
  }

  Future<void> logout() async {
    state = state.copyWith(isLoading: true);
    await _authService.logout();
    state = state.copyWith(isAuthenticated: false, user: null, isLoading: false);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final authService = ref.watch(authServiceProvider);
  final storageService = ref.watch(storageServiceProvider);
  final pushService = ref.watch(pushNotificationServiceProvider);
  return AuthNotifier(authService, storageService, pushService);
});
