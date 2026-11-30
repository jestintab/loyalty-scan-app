import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models/loyalty_card.dart';
import '../ui/async_button.dart';
import 'action_flow.dart';
import 'recent_actions.dart';
import 'scan_notifier.dart';

class MembershipActions extends ConsumerStatefulWidget {
  const MembershipActions({
    super.key,
    required this.card,
    this.showError = true,
    this.canRenew = true,
  });

  final LoyaltyCard card;

  /// False when CheckInActions sits above this on the same card: the scan
  /// state holds one error for both, and it is shown once, up there, so a
  /// failed check-in is not read as a failed renewal (or missed below it).
  final bool showError;

  /// False for a shop cashier, who may only redeem member offers.
  final bool canRenew;

  @override
  ConsumerState<MembershipActions> createState() => _MembershipActionsState();
}

class _MembershipActionsState extends ConsumerState<MembershipActions> {
  static const _options = [3, 6, 12];
  int _months = 3;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(scanProvider);
    final busy = state is ScanFound && state.busy;
    final error = state is ScanFound ? state.actionError : null;
    final card = state is ScanFound ? state.card : widget.card;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          card.membershipNumber ?? 'No membership number',
          style: theme.textTheme.headlineSmall,
        ),
        if (card.membershipCategory != null)
          Text(card.membershipCategory!, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          card.membershipExpiry == null
              ? 'No expiry set'
              : 'Expires ${_formatDate(card.membershipExpiry!)}',
          style: theme.textTheme.bodyMedium,
        ),
        if (widget.canRenew) ...[
          const SizedBox(height: 24),
          Text('Renew for', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final months in _options)
                ChoiceChip(
                  label: Text('$months months'),
                  selected: _months == months,
                  onSelected: (_) => setState(() => _months = months),
                ),
            ],
          ),
          const SizedBox(height: 16),
          AsyncButton(
            label: 'Renew',
            busy: busy,
            onPressed: () => runCardAction(
              context,
              ref,
              cardId: widget.card.cardId,
              action: CardAction.membership,
              proceedLabel: 'Renew anyway',
              run: () =>
                  ref.read(scanProvider.notifier).renewMembership(_months),
              confirmation: (_) =>
                  'Membership renewed by $_months month${_months == 1 ? '' : 's'}.',
            ),
          ),
        ],
        if (widget.showError && error != null) ...[
          const SizedBox(height: 12),
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ],
    );
  }
}

String _formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/${d.year}';
