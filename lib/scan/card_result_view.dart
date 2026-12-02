import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models/loyalty_card.dart';
import '../auth/auth_notifier.dart';
import '../ui/message_view.dart';
import 'check_in_actions.dart';
import 'member_redeem_action.dart';
import 'membership_actions.dart';
import 'multi_service_actions.dart';
import 'points_actions.dart';
import 'reward_actions.dart';

/// The customer, then whatever can be done for their card type.
class CardResultView extends ConsumerWidget {
  const CardResultView({super.key, required this.card});

  final LoyaltyCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A shop cashier may only redeem member offers: the API refuses the rest.
    final cashier = ref.watch(isCashierProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          card.userName?.trim().isNotEmpty == true
              ? card.userName!
              : 'Customer',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (card.userEmail != null)
          Text(card.userEmail!, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 20),
        switch (card.templateType) {
          // Only templates the mall switched on carry offers. Without them a
          // cashier has nothing to do with this card.
          'membership' when cashier && !card.memberOffers => const MessageView(
            icon: Icons.block,
            title: "This card can't be redeemed here.",
            detail: "Member offers aren't turned on for this card.",
          ),
          'membership' => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (card.memberOffers) ...[
                const MemberRedeemAction(),
                const Divider(height: 32),
              ],
              if (card.checkIn != null && !cashier) ...[
                CheckInActions(card: card),
                const Divider(height: 32),
              ],
              MembershipActions(
                card: card,
                showError: card.checkIn == null || cashier,
                canRenew: !cashier,
              ),
            ],
          ),
          _ when cashier => const MessageView(
            icon: Icons.block,
            title: "This card can't be redeemed here.",
            detail: 'Shop cashiers can redeem offers on membership cards only.',
          ),
          'reward' => RewardActions(card: card),
          'multi_service' => MultiServiceActions(card: card),
          'points' => PointsActions(card: card),
          _ => const MessageView(
            icon: Icons.help_outline,
            title: "This card type isn't supported in this app",
            detail: 'Use the web dashboard for this customer.',
          ),
        },
      ],
    );
  }
}
