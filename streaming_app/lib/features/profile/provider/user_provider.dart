import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final userProvider = FutureProvider<UserModel>((ref) async {
  // Mock user data (in a real app, this would fetch from API)
  await Future.delayed(Duration(milliseconds: 500));
  return UserModel(
    id: 1,
    name: 'Saboor',
    email: 'saboor@streamcore.app',
    isSubscribed: true,
    subscriptionExpiry: 'Jan 15, 2025',
  );
});
