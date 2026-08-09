import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../constants/api_endpoints.dart';
import '../navigation/navigator_key.dart';
import '../services/storage_service.dart';
import '../../features/auth/presentation/login_screen.dart';

class ApiClient {
  ApiClient._internal() {
    dio = Dio(
      BaseOptions(
        baseUrl: kIsWeb ? ApiEndpoints.webBaseUrl : ApiEndpoints.baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 25),
        sendTimeout: const Duration(seconds: 20),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          // Retry transient network / 5xx failures (not 4xx).
          final status = e.response?.statusCode;
          final attempt = e.requestOptions.extra['retry_attempt'] as int? ?? 0;
          final canRetry = attempt < 2 &&
              (e.type == DioExceptionType.connectionTimeout ||
                  e.type == DioExceptionType.receiveTimeout ||
                  e.type == DioExceptionType.connectionError ||
                  (status != null && status >= 500));

          if (canRetry) {
            e.requestOptions.extra['retry_attempt'] = attempt + 1;
            await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
            try {
              final response = await dio.fetch(e.requestOptions);
              return handler.resolve(response);
            } catch (_) {
              // fall through to normal error handling
            }
          }

          if (kDebugMode) {
            print(
              '[ApiClient] ❌ ${e.requestOptions.path} → ${e.response?.statusCode}: ${e.message}',
            );
            final data = e.response?.data;
            if (data != null) {
              print('[ApiClient] body: $data');
            }
          }

          if (e.response?.statusCode == 401) {
            // Only force logout when a Bearer token was sent and rejected.
            // Requests that went out without auth must not wipe a valid session.
            final authHeader =
                e.requestOptions.headers['Authorization'] as String?;
            if (authHeader != null && authHeader.isNotEmpty) {
              await _handleUnauthorized(e.requestOptions.path);
            }
          }

          if (e.response?.statusCode == 429) {
            final context = navigatorKey.currentContext;
            if (context != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.white),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Too many requests! Please slow down a bit.',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  backgroundColor: Colors.redAccent.shade700,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  margin: const EdgeInsets.all(16),
                  duration: const Duration(seconds: 4),
                ),
              );
            }
          }

          return handler.next(e);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            print(
              '[ApiClient] ✅ ${response.requestOptions.path} → ${response.statusCode}',
            );
          }
          return handler.next(response);
        },
      ),
    );
  }

  static final ApiClient instance = ApiClient._internal();

  /// Prefer [instance]. Kept for call-sites that still use `ApiClient()`.
  factory ApiClient() => instance;

  late final Dio dio;
  final StorageService _storage = StorageService.instance;
  bool _handlingUnauthorized = false;

  static const _authExemptPaths = [
    'v1/auth/login',
    'v1/auth/register',
    'v1/auth/verify-email-otp',
    'v1/auth/resend-email-otp',
    'v1/auth/forgot-password',
    'v1/auth/verify-reset-otp',
    'v1/auth/reset-password',
  ];

  Future<void> _handleUnauthorized(String path) async {
    final normalized = path.replaceFirst(RegExp(r'^/+'), '');
    final isExempt = _authExemptPaths.any(
      (p) => normalized == p || normalized.endsWith(p),
    );
    if (isExempt || _handlingUnauthorized) return;

    _handlingUnauthorized = true;
    try {
      await _storage.clearAll();
      final nav = navigatorKey.currentState;
      if (nav != null) {
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    } finally {
      _handlingUnauthorized = false;
    }
  }
}
