import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Wraps FlutterSecureStorage to manage the Sanctum Bearer token.
/// Singleton — every ApiClient / AuthService must share the same in-memory cache,
/// otherwise a login that saves the token on one instance is invisible to another
/// that already initialized with a null token (→ 401 → forced logout).
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  /// Prefer [instance]. Kept for call-sites that still use `StorageService()`.
  factory StorageService() => instance;

  static const _tokenKey = 'auth_token';
  static const _userNameKey = 'user_name';
  static const _userEmailKey = 'user_email';
  static const _userIdKey = 'user_id';

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  // In-memory cache to prevent blocking the UI thread with disk reads
  String? _cachedToken;
  String? _cachedName;
  String? _cachedEmail;
  String? _cachedUserId;
  bool _isInitialized = false;

  Future<void> _initCache() async {
    if (_isInitialized) return;
    _cachedToken = await _storage.read(key: _tokenKey);
    _cachedName = await _storage.read(key: _userNameKey);
    _cachedEmail = await _storage.read(key: _userEmailKey);
    _cachedUserId = await _storage.read(key: _userIdKey);
    _isInitialized = true;
  }

  // ── Token ──────────────────────────────────────────────────────────────────

  Future<void> saveToken(String token) async {
    await _initCache();
    _cachedToken = token;
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<String?> getToken() async {
    await _initCache();
    return _cachedToken;
  }

  Future<void> deleteToken() async {
    await _initCache();
    _cachedToken = null;
    await _storage.delete(key: _tokenKey);
  }

  Future<bool> hasToken() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  // ── User Info (cached locally) ─────────────────────────────────────────────

  Future<void> saveUserInfo({
    required String name,
    required String email,
    String? userId,
  }) async {
    await _initCache();
    _cachedName = name;
    _cachedEmail = email;
    await _storage.write(key: _userNameKey, value: name);
    await _storage.write(key: _userEmailKey, value: email);
    if (userId != null && userId.isNotEmpty) {
      _cachedUserId = userId;
      await _storage.write(key: _userIdKey, value: userId);
    }
  }

  Future<String?> getUserName() async {
    await _initCache();
    return _cachedName;
  }

  Future<String?> getUserEmail() async {
    await _initCache();
    return _cachedEmail;
  }

  Future<String?> getUserId() async {
    await _initCache();
    return _cachedUserId;
  }

  // ── Clear All (on logout) ──────────────────────────────────────────────────

  Future<void> clearAll() async {
    _cachedToken = null;
    _cachedName = null;
    _cachedEmail = null;
    _cachedUserId = null;
    _isInitialized = true;
    await _storage.deleteAll();
  }
}
