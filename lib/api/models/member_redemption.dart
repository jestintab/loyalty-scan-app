/// What the API answers when a member offer is redeemed: the 5-character code
/// the cashier reads out, which is also pushed to the member's Wallet card.
class MemberRedemption {
  const MemberRedemption({
    required this.code,
    required this.offerText,
    required this.locationName,
    required this.staffName,
    required this.redeemedAt,
  });

  final String code;

  /// The shop's offer, for example "15% off full-price items". Null when the
  /// mall has not set one for this shop.
  final String? offerText;

  /// The cashier's shop. Null when an owner redeems.
  final String? locationName;
  final String staffName;
  final DateTime redeemedAt;

  factory MemberRedemption.fromJson(Map<String, dynamic> json) {
    final location = json['location'];
    return MemberRedemption(
      code: json['code'] as String,
      offerText: json['offerText'] as String?,
      locationName: location is Map ? location['name'] as String? : null,
      staffName: (json['staffName'] as String?) ?? '',
      redeemedAt:
          DateTime.tryParse((json['redeemedAt'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
