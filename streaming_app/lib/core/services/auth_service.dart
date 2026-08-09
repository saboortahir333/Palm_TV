import 'package:dio/dio.dart';
import '../network/api_client.dart';
import '../services/storage_service.dart';

class AuthResult {
  final bool success;
  final String? token;
  final String? message;
  final Map<String, dynamic>? user;
  final String? errorCode;
  final Map<String, dynamic>? data;

  const AuthResult({
    required this.success,
    this.token,
    this.message,
    this.user,
    this.errorCode,
    this.data,
  });

  bool get requiresEmailVerification =>
      errorCode == 'email_not_verified' ||
      data?['requires_email_verification'] == true;
}

/// Handles all authentication API calls: login, register, logout.
/// After a successful login/register it automatically saves the token
/// via StorageService so the ApiClient picks it up on the next request.
class AuthService {
  final ApiClient _client;
  final StorageService _storage;

  AuthService(this._client, this._storage);

  // ── Login ──────────────────────────────────────────────────────────────────

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.dio.post(
        'v1/auth/login',
        data: {'email': email, 'password': password},
      );

      if (response.data['success'] == true) {
        final token = response.data['data']?['token'] as String?;
        final user = response.data['data']?['user'] as Map<String, dynamic>?;

        if (token != null) {
          await _storage.saveToken(token);
          if (user != null) {
            await _storage.saveUserInfo(
              name: user['name'] ?? '',
              email: user['email'] ?? email,
              userId: user['id']?.toString(),
            );
          }
        }

        return AuthResult(success: true, token: token, user: user);
      }

      return AuthResult(
        success: false,
        message: response.data['message'] ?? 'Login failed',
      );
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map
          ? (data['message'] as String? ??
              data['error'] as String? ??
              'Connection error. Please try again.')
          : 'Connection error. Please try again.';
      return AuthResult(
        success: false,
        message: msg,
        errorCode: data is Map ? data['error_code'] as String? : null,
        data: data is Map ? data['data'] as Map<String, dynamic>? : null,
      );
    }
  }

  // ── Register ───────────────────────────────────────────────────────────────

  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      final response = await _client.dio.post(
        'v1/auth/register',
        data: {
          'name': name,
          'email': email,
          'password': password,
          'password_confirmation': passwordConfirmation,
        },
      );

      if (response.data['success'] == true) {
        // Do not save a session — user must verify email, then sign in
        await _storage.clearAll();
        return AuthResult(
          success: true,
          message: response.data['message'] as String? ??
              'Account created. Please verify your email.',
          user: response.data['data']?['user'] as Map<String, dynamic>?,
          data: response.data['data'] as Map<String, dynamic>?,
        );
      }

      return AuthResult(
        success: false,
        message: response.data['message'] ?? 'Registration failed',
      );
    } on DioException catch (e) {
      final errors = e.response?.data?['errors'] as Map<String, dynamic>?;
      if (errors != null && errors.isNotEmpty) {
        final firstError = (errors.values.first as List).first as String;
        return AuthResult(success: false, message: firstError);
      }
      final msg = e.response?.data?['message'] as String? ??
          'Connection error. Please try again.';
      return AuthResult(success: false, message: msg);
    }
  }

  Future<AuthResult> verifyEmailOtp({
    required String email,
    required String otp,
  }) async {
    try {
      final response = await _client.dio.post(
        'v1/auth/verify-email-otp',
        data: {
          'email': email.trim().toLowerCase(),
          'otp': otp.trim(),
        },
      );

      if (response.data['success'] == true) {
        return AuthResult(
          success: true,
          message: response.data['message'] ?? 'Account verified successfully.',
        );
      }

      return AuthResult(
        success: false,
        message: response.data['message'] ?? 'Invalid verification code.',
      );
    } on DioException catch (e) {
      return AuthResult(success: false, message: _dioErrorMessage(e));
    }
  }

  Future<AuthResult> resendEmailOtp({required String email}) async {
    try {
      final response = await _client.dio.post(
        'v1/auth/resend-email-otp',
        data: {'email': email.trim().toLowerCase()},
      );

      if (response.data['success'] == true || response.statusCode == 200) {
        return AuthResult(
          success: true,
          message: response.data['message'] ??
              'If an unverified account exists, a new code has been sent.',
          data: response.data['data'] as Map<String, dynamic>?,
        );
      }

      return AuthResult(
        success: false,
        message: response.data['message'] ?? 'Failed to resend code.',
      );
    } on DioException catch (e) {
      return AuthResult(success: false, message: _dioErrorMessage(e));
    }
  }

  // ── Logout ─────────────────────────────────────────────────────────────────

  Future<void> logout() async {
    try {
      await _client.dio.post('v1/auth/logout');
    } catch (_) {
      // Even if the server call fails, clear local token
    } finally {
      await _storage.clearAll();
    }
  }

  // ── Forgot Password (OTP flow) ─────────────────────────────────────────────

  Future<AuthResult> forgotPassword({required String email}) async {
    try {
      final response = await _client.dio.post(
        'v1/auth/forgot-password',
        data: {'email': email.trim().toLowerCase()},
      );

      if (response.data['success'] == true || response.statusCode == 200) {
        return AuthResult(
          success: true,
          message: response.data['message'] ??
              'If an account exists for this email, a password reset code has been sent.',
        );
      }

      return AuthResult(
        success: false,
        message: response.data['message'] ?? 'Failed to send reset code.',
      );
    } on DioException catch (e) {
      return AuthResult(success: false, message: _dioErrorMessage(e));
    }
  }

  Future<AuthResult> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    try {
      final response = await _client.dio.post(
        'v1/auth/verify-reset-otp',
        data: {
          'email': email.trim().toLowerCase(),
          'otp': otp.trim(),
        },
      );

      if (response.data['success'] == true) {
        return AuthResult(
          success: true,
          message: response.data['message'] ?? 'Code verified.',
        );
      }

      return AuthResult(
        success: false,
        message: response.data['message'] ?? 'Invalid verification code.',
      );
    } on DioException catch (e) {
      return AuthResult(success: false, message: _dioErrorMessage(e));
    }
  }

  Future<AuthResult> resetPassword({
    required String email,
    required String otp,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      final response = await _client.dio.post(
        'v1/auth/reset-password',
        data: {
          'email': email.trim().toLowerCase(),
          'otp': otp.trim(),
          'password': password,
          'password_confirmation': passwordConfirmation,
        },
      );

      if (response.data['success'] == true) {
        return AuthResult(
          success: true,
          message: response.data['message'] ??
              'Password reset successfully. Please sign in.',
        );
      }

      return AuthResult(
        success: false,
        message: response.data['message'] ?? 'Failed to reset password.',
      );
    } on DioException catch (e) {
      final errors = e.response?.data?['errors'] as Map<String, dynamic>?;
      if (errors != null && errors.isNotEmpty) {
        final firstError = (errors.values.first as List).first as String;
        return AuthResult(success: false, message: firstError);
      }
      return AuthResult(success: false, message: _dioErrorMessage(e));
    }
  }

  String _dioErrorMessage(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final mailError = data['mail_error'] as String?;
      if (mailError != null && mailError.isNotEmpty) {
        return 'Mail error: $mailError';
      }
      final message = data['message'] as String?;
      if (message != null && message.isNotEmpty) return message;
      final error = data['error'] as String?;
      if (error != null && error.isNotEmpty) return error;
    }
    return 'Connection error. Please try again.';
  }

  // ── Current User ───────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> getCurrentUser() async {
    try {
      final response = await _client.dio.get('v1/user');
      if (response.data['success'] == true) {
        return response.data['data'] as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }
}
