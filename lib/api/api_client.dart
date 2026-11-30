import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../auth/auth_notifier.dart';
import 'api_exception.dart';
import 'models/check_in_summary.dart';
import 'models/loyalty_card.dart';
import 'models/member_redemption.dart';
import 'models/scan_log_entry.dart';
import 'models/session.dart';

/// Every call this app makes. An interface rather than a concrete class so
/// tests inject a fake through `apiClientProvider.overrideWithValue(...)`
/// instead of mocking HTTP.
abstract class ApiClient {
  Future<Session> login({required String identifier, required String password});

  /// Swaps [token] — still valid — for a fresh seven-day session. Takes the
  /// token explicitly because it runs during `restore()`, before the auth
  /// state (which the normal header reader reads) holds it.
  Future<Session> refreshSession(String token);

  Future<String> fetchBusinessName(String businessId);

  Future<LoyaltyCard> fetchCard({
    required String cardId,
    required String businessId,
  });

  /// [serviceId] picks the service on a multi-service card; null for any
  /// other card. The same goes for [addToRewards] and [redeem].
  Future<CardActionResult> addStamps({
    required String cardId,
    required String businessId,
    required int increment,
    String? serviceId,
  });

  Future<CardActionResult> addToRewards({
    required String cardId,
    required String businessId,
    String? serviceId,
  });

  Future<CardActionResult> redeem({
    required String cardId,
    required String businessId,
    String? serviceId,
  });

  /// [points] is signed: positive adds, negative deducts.
  Future<PointsResult> adjustPoints({
    required String cardId,
    required String businessId,
    required int points,
  });

  /// A purchase on a points card with a program: a bill [amount], or an
  /// [itemId] with an optional [quantity].
  Future<PointsResult> earnPoints({
    required String cardId,
    required String businessId,
    double? amount,
    String? itemId,
    int? quantity,
  });

  /// Redeem on a points card with a program: [readyId] picks a ready reward
  /// (convert mode, oldest if null); [rewardId] picks a reward to buy
  /// (choose mode).
  Future<PointsResult> redeemPointsReward({
    required String cardId,
    required String businessId,
    String? readyId,
    String? rewardId,
  });

  Future<MembershipResult> renewMembership({
    required String cardId,
    required String businessId,
    required int expiryMonths,
  });

  Future<CheckInSummary> checkIn({
    required String cardId,
    required String businessId,
  });

  /// Redeems the cashier's shop offer on a membership card. The answer's code
  /// is also pushed to the member's phone.
  Future<MemberRedemption> redeemMemberOffer({
    required String cardId,
    required String businessId,
  });

  Future<ScanLogPage> fetchScanLog({
    required String businessId,
    String? cursor,
    int limit = 20,
  });
}

class HttpApiClient implements ApiClient {
  HttpApiClient({
    required this.baseUrl,
    http.Client? httpClient,
    String? Function()? tokenReader,
  }) : _http = httpClient ?? http.Client(),
       _tokenReader = tokenReader ?? (() => null);

  final String baseUrl;
  final http.Client _http;
  final String? Function() _tokenReader;

  Map<String, String> _headers([String? tokenOverride]) {
    final token = tokenOverride ?? _tokenReader();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Path segments are encoded, never interpolated raw: a card id comes off a
  /// QR code a customer's phone displays, which is not somewhere to take a URL
  /// on trust.
  Uri _uri(List<String> segments, [Map<String, String>? query]) {
    final base = Uri.parse(baseUrl);
    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((s) => s.isNotEmpty),
        ...segments,
      ],
      queryParameters: query,
    );
  }

  Future<Map<String, dynamic>> _send(
    String method,
    Uri uri, {
    Object? body,
    String? token,
  }) async {
    late http.Response response;
    try {
      final request = http.Request(method, uri)
        ..headers.addAll(_headers(token));
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _http.send(request);
      response = await http.Response.fromStream(streamed);
    } on ApiException {
      rethrow;
    } catch (_) {
      // Any transport-layer failure — DNS, refused connection, timeout — is
      // one thing to the person holding the phone.
      throw ApiException.network();
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException.fromResponse(response.statusCode, response.body);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        ApiErrorKind.server,
        'Something went wrong at our end. Please try again.',
      );
    }
    return decoded;
  }

  @override
  Future<Session> login({
    required String identifier,
    required String password,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'auth', 'login']),
      body: {'identifier': identifier, 'password': password},
    );
    return Session.fromJson(json);
  }

  @override
  Future<Session> refreshSession(String token) async {
    final json = await _send(
      'POST',
      _uri(['api', 'auth', 'refresh']),
      token: token,
    );
    return Session.fromJson(json);
  }

  @override
  Future<String> fetchBusinessName(String businessId) async {
    final json = await _send('GET', _uri(['api', 'business', businessId]));
    return (json['businessName'] as String?) ?? businessId;
  }

  @override
  Future<LoyaltyCard> fetchCard({
    required String cardId,
    required String businessId,
  }) async {
    final json = await _send(
      'GET',
      _uri(['api', 'passes', cardId], {'businessId': businessId}),
    );
    return LoyaltyCard.fromJson(json);
  }

  @override
  Future<CardActionResult> addStamps({
    required String cardId,
    required String businessId,
    required int increment,
    String? serviceId,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', cardId, 'stamp']),
      // Only on multi-service cards: the API refuses a serviceId anywhere else.
      body: {
        'businessId': businessId,
        'increment': increment,
        'serviceId': ?serviceId,
      },
    );
    return CardActionResult.fromJson(json);
  }

  @override
  Future<CardActionResult> addToRewards({
    required String cardId,
    required String businessId,
    String? serviceId,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', cardId, 'add-reward']),
      body: {'businessId': businessId, 'serviceId': ?serviceId},
    );
    return CardActionResult.fromJson(json);
  }

  @override
  Future<CardActionResult> redeem({
    required String cardId,
    required String businessId,
    String? serviceId,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', cardId, 'redeem']),
      body: {'businessId': businessId, 'serviceId': ?serviceId},
    );
    return CardActionResult.fromJson(json);
  }

  @override
  Future<PointsResult> adjustPoints({
    required String cardId,
    required String businessId,
    required int points,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', 'points', cardId]),
      body: {'businessId': businessId, 'points': points},
    );
    return PointsResult.fromJson(json);
  }

  @override
  Future<PointsResult> earnPoints({
    required String cardId,
    required String businessId,
    double? amount,
    String? itemId,
    int? quantity,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', 'points', cardId, 'earn']),
      body: {
        'businessId': businessId,
        'amount': ?amount,
        'itemId': ?itemId,
        'quantity': ?quantity,
      },
    );
    return PointsResult.fromJson(json);
  }

  @override
  Future<PointsResult> redeemPointsReward({
    required String cardId,
    required String businessId,
    String? readyId,
    String? rewardId,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', 'points', cardId, 'redeem']),
      body: {
        'businessId': businessId,
        'readyId': ?readyId,
        'rewardId': ?rewardId,
      },
    );
    return PointsResult.fromJson(json);
  }

  @override
  Future<MembershipResult> renewMembership({
    required String cardId,
    required String businessId,
    required int expiryMonths,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', 'membership', cardId]),
      body: {'businessId': businessId, 'expiryMonths': expiryMonths},
    );
    return MembershipResult.fromJson(json);
  }

  @override
  Future<CheckInSummary> checkIn({
    required String cardId,
    required String businessId,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', cardId, 'check-in']),
      body: {'businessId': businessId},
    );
    return CheckInSummary.fromJson(json['checkIn']) ??
        const CheckInSummary(visits: 0, lastCheckInAt: null);
  }

  @override
  Future<MemberRedemption> redeemMemberOffer({
    required String cardId,
    required String businessId,
  }) async {
    final json = await _send(
      'POST',
      _uri(['api', 'passes', 'membership', cardId, 'redeem']),
      body: {'businessId': businessId},
    );
    return MemberRedemption.fromJson(json);
  }

  @override
  Future<ScanLogPage> fetchScanLog({
    required String businessId,
    String? cursor,
    int limit = 20,
  }) async {
    final json = await _send(
      'GET',
      _uri(
        ['api', 'passes', 'scan-log'],
        {'businessId': businessId, 'limit': '$limit', 'cursor': ?cursor},
      ),
    );
    return ScanLogPage.fromJson(json);
  }
}

// app.qwallet.me, not api.qwallet.me: the API and the dashboard are served
// from the same host — /health there answers with the database status, and
// NEXT_PUBLIC_API_URL in the dashboard points at it too. There is no
// api.qwallet.me; it does not resolve.
const _baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://app.qwallet.me',
);

final apiClientProvider = Provider<ApiClient>((ref) {
  // read, not watch: rebuilding the client on every auth change would drop
  // in-flight requests. The reader closes over the notifier, so the token it
  // returns is always current.
  return HttpApiClient(
    baseUrl: _baseUrl,
    tokenReader: () => ref.read(authProvider.notifier).token,
  );
});
