import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mock profile user — superseded by [authProvider] + [subscriptionProvider].
/// Kept only so older imports do not break; do not use for new UI.
@Deprecated('Use authProvider and subscriptionProvider instead')
class UserModel {
  final int id;
  final String name;
  final String email;
  final bool isSubscribed;
  final String subscriptionExpiry;

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.isSubscribed,
    required this.subscriptionExpiry,
  });
}

@Deprecated('Use subscriptionProvider instead')
final userProvider = FutureProvider<UserModel>((ref) async {
  return UserModel(
    id: 0,
    name: 'User',
    email: '',
    isSubscribed: false,
    subscriptionExpiry: '',
  );
});
