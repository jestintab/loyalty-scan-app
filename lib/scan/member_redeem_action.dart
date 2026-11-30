import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/models/member_redemption.dart';
import '../home/home_notifier.dart';
import '../ui/async_button.dart';
import 'scan_notifier.dart';

/// Redeem on a membership card (mall member offers). The API answers with a
/// 5-character code, also pushed to the member's phone; the cashier reads it
/// off the dialog, so unlike other actions this one ends on a dialog rather
/// than a snackbar, and only Done sends the till back home.
class MemberRedeemAction extends ConsumerWidget {
  const MemberRedeemAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(scanProvider);
    final busy = state is ScanFound && state.busy;
    return AsyncButton(
      label: 'Redeem',
      busy: busy,
      onPressed: () => _redeem(context, ref),
    );
  }

  Future<void> _redeem(BuildContext context, WidgetRef ref) async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Redeem the member offer?'),
        content: const Text(
          "A code will be created and sent to the member's phone. "
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Redeem'),
          ),
        ],
      ),
    );
    if (proceed != true || !context.mounted) return;

    final result = await ref.read(scanProvider.notifier).redeemMemberOffer();
    // A refusal is already shown on the card by the scan state.
    if (result == null || !context.mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _CodeDialog(result: result),
    );
    if (!context.mounted) return;
    context.go('/home');
    ref.read(homeProvider.notifier).load();
  }
}

class _CodeDialog extends StatelessWidget {
  const _CodeDialog({required this.result});

  final MemberRedemption result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: Icon(Icons.check_circle, color: theme.colorScheme.primary),
      title: const Text('Offer redeemed'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: theme.colorScheme.inverseSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              result.code,
              key: const Key('redemption-code'),
              textAlign: TextAlign.center,
              style: theme.textTheme.displaySmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                letterSpacing: 6,
                color: theme.colorScheme.onInverseSurface,
              ),
            ),
          ),
          if (result.offerText != null) ...[
            const SizedBox(height: 12),
            Text(
              result.offerText!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            "Sent to the member's phone",
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
