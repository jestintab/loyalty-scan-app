import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:qwallet_scan/api/api_client.dart';
import 'package:qwallet_scan/api/api_exception.dart';
import 'package:qwallet_scan/api/models/check_in_summary.dart';
import 'package:qwallet_scan/api/models/loyalty_card.dart';
import 'package:qwallet_scan/api/models/member_redemption.dart';
import 'package:qwallet_scan/api/models/scan_log_entry.dart';
import 'package:qwallet_scan/auth/auth_notifier.dart';
import 'package:qwallet_scan/logs/scan_log_tile.dart';
import 'package:qwallet_scan/scan/card_result_view.dart';
import 'package:qwallet_scan/scan/scan_notifier.dart';

import '../support/fake_api_client.dart';

/// Mall member offers: Redeem on a membership card shows a one-time code, and a
/// shop cashier sees nothing but that.
LoyaltyCard base({
  required String type,
  CheckInSummary? checkIn,
  bool memberOffers = true,
}) => LoyaltyCard(
  cardId: 'ABC1234567',
  businessId: 'mall',
  userName: 'Sara',
  userEmail: null,
  userPhone: null,
  templateType: type,
  stampCount: 0,
  rewardsAvailable: 0,
  stampsRequired: type == 'reward' ? 10 : 0,
  rewardDescription: '',
  businessName: 'Pearl Mall',
  pointsBalance: 0,
  pointsExpiry: null,
  membershipNumber: type == 'membership' ? 'PC-10482' : null,
  membershipCategory: null,
  membershipExpiry: null,
  checkIn: checkIn,
  memberOffers: type == 'membership' && memberOffers,
);

final redemption = MemberRedemption(
  code: 'K7M4X',
  offerText: '15% off full-price items',
  locationName: 'Nike',
  staffName: 'Ahmed',
  redeemedAt: DateTime.utc(2026, 11, 30, 10),
);

final visits = CheckInSummary(
  visits: 2,
  lastCheckInAt: DateTime.utc(2026, 11, 28, 16, 35),
);

void main() {
  late FakeApiClient api;

  Future<void> pump(
    WidgetTester tester,
    LoyaltyCard c, {
    bool cashier = false,
  }) async {
    api = FakeApiClient()
      ..card = c
      ..redemptionResult = redemption;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          businessIdProvider.overrideWithValue('mall'),
          isCashierProvider.overrideWithValue(cashier),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => Scaffold(body: CardResultView(card: c)),
              ),
              GoRoute(
                path: '/home',
                builder: (_, _) =>
                    const Scaffold(body: Center(child: Text('Dashboard'))),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.container().read(scanProvider.notifier).lookUp(c.cardId);
    await tester.pumpAndSettle();
  }

  Future<void> tapRedeem(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Redeem'));
    await tester.pumpAndSettle();
  }

  testWidgets('a membership card offers Redeem alongside Check in and Renew', (
    tester,
  ) async {
    await pump(tester, base(type: 'membership', checkIn: visits));

    expect(find.widgetWithText(FilledButton, 'Redeem'), findsOneWidget);
    expect(find.text('Check in'), findsOneWidget);
    expect(find.text('Renew'), findsOneWidget);
  });

  testWidgets('Redeem asks first, then shows the code', (tester) async {
    await pump(tester, base(type: 'membership'));

    await tapRedeem(tester);
    expect(find.text('Redeem the member offer?'), findsOneWidget);
    expect(
      find.text(
        "A code will be created and sent to the member's phone. "
        'This cannot be undone.',
      ),
      findsOneWidget,
    );
    expect(api.actions, isEmpty);

    await tester.tap(find.widgetWithText(TextButton, 'Redeem'));
    await tester.pumpAndSettle();

    expect(api.actions, ['redeemMemberOffer']);
    expect(find.text('Offer redeemed'), findsOneWidget);
    expect(find.text('K7M4X'), findsOneWidget);
    expect(find.text('15% off full-price items'), findsOneWidget);
    expect(find.text("Sent to the member's phone"), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsOneWidget);
  });

  testWidgets('Cancel does not redeem', (tester) async {
    await pump(tester, base(type: 'membership'));

    await tapRedeem(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(api.actions, isEmpty);
    expect(find.text('Offer redeemed'), findsNothing);
  });

  testWidgets('a refusal is shown on the card, with no code', (tester) async {
    await pump(tester, base(type: 'membership'));
    api.actionError = ApiException.fromResponse(
      409,
      '{"error":"Already redeemed at this shop today","code":"already_redeemed"}',
    );

    await tapRedeem(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Redeem'));
    await tester.pumpAndSettle();

    expect(find.text('Already redeemed at this shop today'), findsOneWidget);
    expect(find.text('Offer redeemed'), findsNothing);
  });

  testWidgets('a cashier sees Redeem but no Check in and no Renew', (
    tester,
  ) async {
    await pump(
      tester,
      base(type: 'membership', checkIn: visits),
      cashier: true,
    );

    expect(find.widgetWithText(FilledButton, 'Redeem'), findsOneWidget);
    expect(find.text('Check in'), findsNothing);
    expect(find.text('Renew'), findsNothing);
    expect(find.text('Renew for'), findsNothing);
  });

  testWidgets('a membership card without member offers has no Redeem', (
    tester,
  ) async {
    await pump(
      tester,
      base(type: 'membership', checkIn: visits, memberOffers: false),
    );

    expect(find.widgetWithText(FilledButton, 'Redeem'), findsNothing);
    expect(find.text('Check in'), findsOneWidget);
    expect(find.text('Renew'), findsOneWidget);
  });

  testWidgets("a cashier is told a card without member offers can't be used", (
    tester,
  ) async {
    await pump(
      tester,
      base(type: 'membership', checkIn: visits, memberOffers: false),
      cashier: true,
    );

    expect(find.text("This card can't be redeemed here."), findsOneWidget);
    expect(
      find.text("Member offers aren't turned on for this card."),
      findsOneWidget,
    );
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets("a cashier scanning another card type is told it can't be used", (
    tester,
  ) async {
    await pump(tester, base(type: 'reward'), cashier: true);

    expect(find.text("This card can't be redeemed here."), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('a redeemed offer reads as such in the scan log', (tester) async {
    final entry = ScanLogEntry.fromJson({
      'id': 1,
      'type': 'redeem_offer',
      'cardId': 'ABC1234567',
      'staffName': 'Ahmed',
      'customerName': 'Sara',
      'stampsAdded': 0,
      'stampsBefore': 0,
      'stampsAfter': 0,
      'loggedAt': '2026-11-30T10:00:00.000Z',
    });
    expect(entry.type, ScanLogType.offerRedeem);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ScanLogTile(entry: entry)),
      ),
    );
    expect(find.text('Offer redeemed · Ahmed'), findsOneWidget);
  });
}
