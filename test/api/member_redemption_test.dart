import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qwallet_scan/api/api_client.dart';
import 'package:qwallet_scan/api/models/member_redemption.dart';
import 'package:qwallet_scan/api/models/session.dart';
import 'package:qwallet_scan/auth/auth_notifier.dart';
import 'package:qwallet_scan/auth/token_store.dart';

import '../support/fake_api_client.dart';

/// Shop cashiers (mall member offers): the session flag, the redeem call and
/// what it returns.
void main() {
  group('Session.cashier', () {
    test('reads cashier: true', () {
      final session = Session.fromJson(
        jsonDecode('''
        {"token":"jwt","user":{"id":7,"email":null,"name":"Till",
         "role":"staff","businessIds":["mall"],"cashier":true}}
      '''),
      );
      expect(session.cashier, isTrue);
    });

    test('an older response without the flag is not a cashier', () {
      final session = Session.fromJson(
        jsonDecode('''
        {"token":"jwt","user":{"id":7,"email":null,"name":"Sam",
         "role":"staff","businessIds":["mall"]}}
      '''),
      );
      expect(session.cashier, isFalse);
    });
  });

  group('StoredAuth.cashier', () {
    test('survives the round trip through storage', () {
      const auth = StoredAuth(
        token: 't',
        name: 'Till',
        role: 'staff',
        businessIds: ['mall'],
        businessId: 'mall',
        cashier: true,
      );
      final back = StoredAuth.fromJson(auth.toJson());
      expect(back.cashier, isTrue);
      expect(back.withBusiness('mall').cashier, isTrue);
    });

    test('a session stored before the flag existed is not a cashier', () {
      final back = StoredAuth.fromJson({
        'token': 't',
        'name': 'Sam',
        'role': 'staff',
        'businessIds': ['mall'],
        'businessId': 'mall',
      });
      expect(back.cashier, isFalse);
    });
  });

  test('signing in as a cashier marks the session as a cashier', () async {
    final api = FakeApiClient()
      ..loginResult = const Session(
        token: 'jwt',
        userId: 7,
        email: null,
        name: 'Till',
        role: 'staff',
        businessIds: ['mall'],
        cashier: true,
      );
    final store = FakeTokenStore();
    final container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(store),
      ],
    );

    await container.read(authProvider.notifier).signIn('till', 'pw');

    expect(store.stored!.cashier, isTrue);
    expect(container.read(isCashierProvider), isTrue);
  });

  group('MemberRedemption', () {
    test('reads the redeem response', () {
      final r = MemberRedemption.fromJson({
        'code': 'K7M4X',
        'offerText': '15% off full-price items',
        'location': {'id': 3, 'name': 'Nike'},
        'staffName': 'Ahmed',
        'redeemedAt': '2026-11-30T10:00:00.000Z',
      });
      expect(r.code, 'K7M4X');
      expect(r.offerText, '15% off full-price items');
      expect(r.locationName, 'Nike');
      expect(r.staffName, 'Ahmed');
      expect(r.redeemedAt, DateTime.utc(2026, 11, 30, 10));
    });

    test('an owner has no shop and the offer may be unset', () {
      final r = MemberRedemption.fromJson({
        'code': 'K7M4X',
        'offerText': null,
        'location': null,
        'staffName': 'Owner',
        'redeemedAt': '2026-11-30T10:00:00.000Z',
      });
      expect(r.offerText, isNull);
      expect(r.locationName, isNull);
    });
  });

  test('redeemMemberOffer posts the business to the redeem route', () async {
    final sent = <http.Request>[];
    final client = HttpApiClient(
      baseUrl: 'https://api.test',
      tokenReader: () => 'jwt',
      httpClient: MockClient((request) async {
        sent.add(request);
        return http.Response(
          jsonEncode({
            'code': 'K7M4X',
            'offerText': null,
            'location': {'id': 3, 'name': 'Nike'},
            'staffName': 'Ahmed',
            'redeemedAt': '2026-11-30T10:00:00.000Z',
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final r = await client.redeemMemberOffer(
      cardId: 'card-1',
      businessId: 'mall',
    );

    expect(sent.single.method, 'POST');
    expect(
      sent.single.url.toString(),
      'https://api.test/api/passes/membership/card-1/redeem',
    );
    expect(jsonDecode(sent.single.body), {'businessId': 'mall'});
    expect(r.code, 'K7M4X');
  });
}
