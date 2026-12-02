import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qwallet_scan/api/models/loyalty_card.dart';
import 'package:qwallet_scan/api/models/points_program.dart';
import 'package:qwallet_scan/api/models/scan_log_entry.dart';
import 'package:qwallet_scan/api/models/session.dart';

void main() {
  group('Session', () {
    test('reads the token and the businesses the user is linked to', () {
      final session = Session.fromJson(
        jsonDecode('''
        {"token":"jwt","user":{"id":7,"email":"s@x.qa","name":"Sam",
         "role":"staff","businessIds":["biz-1","biz-2"]}}
      '''),
      );

      expect(session.token, 'jwt');
      expect(session.userId, 7);
      expect(session.name, 'Sam');
      expect(session.role, 'staff');
      expect(session.businessIds, ['biz-1', 'biz-2']);
    });

    test('reads the user id the API actually sends, which is a string', () {
      // users.id is BIGSERIAL, and node-postgres hands BIGINT back as a
      // string. A cast to int here threw on every single sign-in.
      final session = Session.fromJson(
        jsonDecode('''
        {"token":"jwt","user":{"id":"2","email":"s@x.qa","name":"Sam",
         "role":"staff","businessIds":["biz-1"]}}
      '''),
      );

      expect(session.userId, 2);
    });

    test('a user linked to nothing yields an empty list, not a crash', () {
      final session = Session.fromJson(
        jsonDecode('''
        {"token":"jwt","user":{"id":7,"email":"s@x.qa","name":"Sam",
         "role":"business","businessIds":[]}}
      '''),
      );

      expect(session.businessIds, isEmpty);
    });
  });

  group('LoyaltyCard', () {
    test('reads a reward card, flattening the merchantData it needs', () {
      final card = LoyaltyCard.fromJson(
        jsonDecode('''
        {"cardId":"ABC123","businessId":"biz-1","userName":"Ali",
         "userEmail":"a@b.qa","userPhone":"+97433123456","templateType":"reward",
         "stampCount":7,"rewardsAvailable":1,"pointsBalance":0,
         "pointsExpiry":null,"membershipNumber":null,"membershipCategory":null,
         "membershipExpiry":null,
         "merchantData":{"businessName":"Wake Qatar",
          "rewardDescription":"A free flat white","stampsRequired":10}}
      '''),
      );

      expect(card.cardId, 'ABC123');
      expect(card.templateType, 'reward');
      expect(card.stampCount, 7);
      expect(card.stampsRequired, 10);
      expect(card.rewardsAvailable, 1);
      expect(card.rewardDescription, 'A free flat white');
      expect(card.businessName, 'Wake Qatar');
    });

    test('parses the nulls the API really sends on a reward card', () {
      // pointsExpiry, membershipExpiry and userPhone are all null on a reward
      // card — the API returns every field for every type.
      final card = LoyaltyCard.fromJson(
        jsonDecode('''
        {"cardId":"ABC123","businessId":"biz-1","userName":"Ali",
         "userEmail":"a@b.qa","userPhone":null,"templateType":"reward",
         "stampCount":0,"rewardsAvailable":0,"pointsBalance":0,
         "pointsExpiry":null,"membershipNumber":null,"membershipCategory":null,
         "membershipExpiry":null,"merchantData":{}}
      '''),
      );

      expect(card.userPhone, isNull);
      expect(card.pointsExpiry, isNull);
      expect(card.membershipExpiry, isNull);
      expect(card.stampsRequired, 0);
      expect(card.rewardDescription, '');
      expect(card.businessName, isNull);
    });

    test('reads a count that arrives as a string', () {
      // node-postgres returns BIGINT and NUMERIC as strings, and this API has
      // handed a bare id back as one before now. A count that silently became
      // 0 would read as an empty card at the counter.
      final card = LoyaltyCard.fromJson(
        jsonDecode('''
        {"cardId":"ABC123","businessId":"biz-1","userName":"Ali",
         "userEmail":null,"userPhone":null,"templateType":"reward",
         "stampCount":"7","rewardsAvailable":"1","pointsBalance":"250",
         "pointsExpiry":null,"membershipNumber":null,"membershipCategory":null,
         "membershipExpiry":null,"merchantData":{"stampsRequired":"10"}}
      '''),
      );

      expect(card.stampCount, 7);
      expect(card.rewardsAvailable, 1);
      expect(card.pointsBalance, 250);
      expect(card.stampsRequired, 10);
    });

    test(
      'a count that is neither a number nor a numeric string reads as zero',
      () {
        final card = LoyaltyCard.fromJson(
          jsonDecode('''
        {"cardId":"ABC123","businessId":"biz-1","userName":null,
         "userEmail":null,"userPhone":null,"templateType":"reward",
         "stampCount":"not-a-number","rewardsAvailable":null,"pointsBalance":0,
         "pointsExpiry":null,"membershipNumber":null,"membershipCategory":null,
         "membershipExpiry":null,"merchantData":{}}
      '''),
        );

        expect(card.stampCount, 0);
        expect(card.rewardsAvailable, 0);
      },
    );

    test('reads a membership card, including its dates', () {
      final card = LoyaltyCard.fromJson(
        jsonDecode('''
        {"cardId":"M1","businessId":"biz-1","userName":"Ali","userEmail":null,
         "userPhone":null,"templateType":"membership","stampCount":0,
         "rewardsAvailable":0,"pointsBalance":0,"pointsExpiry":null,
         "membershipNumber":"MBR-0007","membershipCategory":"Gold",
         "membershipExpiry":"2027-01-31T00:00:00.000Z","merchantData":{}}
      '''),
      );

      expect(card.membershipNumber, 'MBR-0007');
      expect(card.membershipCategory, 'Gold');
      expect(card.membershipExpiry, DateTime.utc(2027, 1, 31));
      // No memberOffers in the response (an older API): no Redeem.
      expect(card.memberOffers, isFalse);
    });

    test('reads memberOffers', () {
      final card = LoyaltyCard.fromJson({
        'cardId': 'M1',
        'businessId': 'mall',
        'templateType': 'membership',
        'memberOffers': true,
        'merchantData': <String, dynamic>{},
      });

      expect(card.memberOffers, isTrue);
    });
  });

  group('ScanLogPage', () {
    test('reads both row types out of the union the API returns', () {
      final page = ScanLogPage.fromJson(
        jsonDecode('''
        {"scanLog":[
          {"id":2,"type":"redemption","cardId":"ABC123","staffName":"Sam",
           "customerName":"Ali","customerEmail":"a@b.qa","stampsAdded":10,
           "stampsBefore":10,"stampsAfter":0,
           "loggedAt":"2026-09-07T09:15:00.000Z"},
          {"id":1,"type":"stamp","cardId":"ABC123","staffName":null,
           "customerName":"Ali","customerEmail":"a@b.qa","stampsAdded":1,
           "stampsBefore":6,"stampsAfter":7,
           "loggedAt":"2026-09-07T08:00:00.000Z"}],
         "hasMore":true,"nextCursor":"2026-09-07T08:00:00.000Z"}
      '''),
      );

      expect(page.entries, hasLength(2));
      expect(page.entries.first.type, ScanLogType.redemption);
      expect(page.entries.last.type, ScanLogType.stamp);
      expect(page.entries.last.staffName, isNull);
      expect(page.hasMore, isTrue);
      expect(page.nextCursor, '2026-09-07T08:00:00.000Z');
    });

    test('the last page has no cursor', () {
      final page = ScanLogPage.fromJson(
        jsonDecode('{"scanLog":[],"hasMore":false,"nextCursor":null}'),
      );

      expect(page.entries, isEmpty);
      expect(page.hasMore, isFalse);
      expect(page.nextCursor, isNull);
    });
  });

  group('LoyaltyCard services', () {
    test('reads each service of a multi-service card', () {
      final card = LoyaltyCard.fromJson(
        jsonDecode('''
        {"cardId":"MSC1234567","businessId":"biz-1","templateType":"multi_service",
         "stampCount":3,"rewardsAvailable":1,"merchantData":{"stampsRequired":0},
         "services":[
           {"id":"s1","name":"Mani/Pedi","stampCount":2,"stampsRequired":5,
            "rewardsAvailable":1,"stampsUntilReward":3,
            "currentReward":{"description":"Free mani/pedi","label":null},
            "rewardMilestones":[]},
           {"id":"s2","name":"Blowdry","stampCount":"1","stampsRequired":"6",
            "rewardsAvailable":0,"stampsUntilReward":2,
            "currentReward":{"description":"20% off","label":null},
            "rewardMilestones":[
              {"stampsRequired":3,"rewardDescription":"20% off","rewardLabel":null},
              {"stampsRequired":3,"rewardDescription":"Free","rewardLabel":null}]}
         ]}
      '''),
      );

      expect(card.services.map((s) => s.id), ['s1', 's2']);
      expect(card.services[0].name, 'Mani/Pedi');
      expect(card.services[0].rewardsAvailable, 1);
      expect(card.services[0].rewardDescription, 'Free mani/pedi');
      expect(card.services[0].isLadder, isFalse);
      // Counts that arrive as strings still read (node-postgres BIGINT).
      expect(card.services[1].stampCount, 1);
      expect(card.services[1].stampsRequired, 6);
      expect(card.services[1].isLadder, isTrue);
      expect(card.services[1].stampsUntilReward, 2);
    });

    test('a reward card, or an older response, has no services', () {
      final card = LoyaltyCard.fromJson(
        jsonDecode('''
        {"cardId":"ABC1234567","businessId":"biz-1","templateType":"reward",
         "stampCount":3,"rewardsAvailable":0,"merchantData":{"stampsRequired":10}}
      '''),
      );
      expect(card.services, isEmpty);
    });

    test('an action result carries services when the API sends them', () {
      final withServices = CardActionResult.fromJson({
        'stampCount': 5,
        'rewardsAvailable': 1,
        'services': [
          {
            'id': 's1',
            'name': 'Mani/Pedi',
            'stampCount': 4,
            'stampsRequired': 5,
            'rewardsAvailable': 1,
            'stampsUntilReward': 1,
            'currentReward': {'description': 'Free', 'label': null},
            'rewardMilestones': [],
          },
        ],
      });
      expect(withServices.services.single.stampCount, 4);

      final without = CardActionResult.fromJson({
        'stampCount': 4,
        'stampsRequired': 10,
        'rewardsAvailable': 0,
      });
      expect(without.services, isEmpty);
    });

    test(
      'withServiceState replaces services and totals, keeping the customer',
      () {
        final card = LoyaltyCard.fromJson(
          jsonDecode('''
          {"cardId":"MSC1234567","businessId":"biz-1","templateType":"multi_service",
           "userName":"Mithayel","stampCount":3,"rewardsAvailable":1,"services":[]}
        '''),
        );
        final next = card.withServiceState(
          services: [CardService.missing('s1')],
          stampCount: 7,
          rewardsAvailable: 2,
        );
        expect(next.userName, 'Mithayel');
        expect(next.templateType, 'multi_service');
        expect(next.stampCount, 7);
        expect(next.rewardsAvailable, 2);
        expect(next.services.single.id, 's1');
      },
    );
  });

  group('PointsProgramView', () {
    final json = {
      'earn': {'method': 'amount', 'rate': 1},
      'mode': 'convert',
      'rewards': [
        {'id': 'r1', 'name': 'Free coffee', 'points': 100, 'imageUrl': null},
        {'id': 'r2', 'name': 'Free lunch', 'points': 200, 'imageUrl': null},
      ],
      'readyRewards': [
        {'readyId': 'rd1', 'rewardId': 'r1', 'name': 'Free coffee'},
      ],
      'nextReward': {'id': 'r2', 'name': 'Free lunch', 'pointsToGo': 70},
    };

    test('parses the API view', () {
      final v = PointsProgramView.fromJson(json)!;
      expect(v.earnMethod, 'amount');
      expect(v.rate, 1);
      expect(v.mode, 'convert');
      expect(v.readyRewards.single.readyId, 'rd1');
      expect(v.readyRewards.single.name, 'Free coffee');
      expect(v.nextReward!.pointsToGo, 70);
    });

    test('null and non-maps parse to null (older APIs, manual cards)', () {
      expect(PointsProgramView.fromJson(null), isNull);
      expect(PointsProgramView.fromJson('x'), isNull);
    });

    test('preview uses integer cents and rounds down', () {
      final v = PointsProgramView.fromJson(json)!;
      expect(v.pointsForAmount('87.50'), 87);
      expect(v.pointsForAmount('0.5'), 0);
      expect(v.pointsForAmount('1.234'), isNull);
      expect(v.pointsForAmount(''), isNull);
      final hundred = PointsProgramView.fromJson({
        ...json,
        'earn': {'method': 'amount', 'rate': 100},
      })!;
      expect(hundred.pointsForAmount('0.29'), 29);
      final half = PointsProgramView.fromJson({
        ...json,
        'earn': {'method': 'amount', 'rate': 0.5},
      })!;
      expect(half.pointsForAmount('87.50'), 43);
    });

    test(
      'LoyaltyCard reads pointsProgram from the lookup and keeps it on copies',
      () {
        final card = LoyaltyCard.fromJson({
          'cardId': 'ABC1234567',
          'businessId': 'biz-1',
          'templateType': 'points',
          'pointsBalance': 130,
          'pointsProgram': json,
        });
        expect(card.pointsProgram!.nextReward!.name, 'Free lunch');
        expect(
          card
              .withPointsState(pointsBalance: 1, pointsExpiry: null)
              .pointsProgram,
          isNotNull,
        );
      },
    );

    test(
      'PointsResult reads the program fields; older adjust replies still parse',
      () {
        final r = PointsResult.fromJson({
          'pointsBalance': 167,
          'pointsExpiry': null,
          'pointsEarned': 87,
          'rewardsIssued': ['Free coffee'],
          'readyRewards': json['readyRewards'],
          'pointsProgram': json,
        });
        expect(r.pointsEarned, 87);
        expect(r.rewardsIssued, ['Free coffee']);
        expect(r.readyRewards.single.readyId, 'rd1');
        final old = PointsResult.fromJson({
          'success': true,
          'pointsBalance': 5,
          'pointsExpiry': null,
        });
        expect(old.pointsBalance, 5);
        expect(old.pointsProgram, isNull);
      },
    );
  });
}
