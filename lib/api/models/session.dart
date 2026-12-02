/// A signed-in user plus the token that authenticates them.
class Session {
  const Session({
    required this.token,
    required this.userId,
    required this.email,
    required this.name,
    required this.role,
    required this.businessIds,
    this.cashier = false,
  });

  final String token;
  final int userId;
  final String? email;
  final String name;

  /// 'admin', 'business', 'staff' or 'customer'. The last cannot use this app —
  /// AuthNotifier refuses it before the token is stored.
  final String role;

  /// Every business this user may act on. Empty is a real state: an owner can
  /// unlink a staff member from their last shop.
  final List<String> businessIds;

  /// A shop cashier: may look up cards and redeem member offers, nothing
  /// else. The API refuses everything else for this session anyway; the app
  /// hides what would only fail.
  final bool cashier;

  factory Session.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map).cast<String, dynamic>();
    return Session(
      token: json['token'] as String,
      userId: _int(user['id']),
      email: user['email'] as String?,
      name: (user['name'] as String?) ?? '',
      role: user['role'] as String,
      businessIds: ((user['businessIds'] as List?) ?? const [])
          .map((e) => e as String)
          .toList(),
      cashier: user['cashier'] == true,
    );
  }
}

/// users.id is BIGSERIAL, and node-postgres returns BIGINT as a string. Casting
/// straight to int threw on every sign-in — the same trap LoyaltyCard's counts
/// sit behind.
int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}
