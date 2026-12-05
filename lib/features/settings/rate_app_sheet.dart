import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/open_ticket_sheet.dart';

/// "Enjoying NYTO?" — Yes logs positive feedback to NYTO ops as a FEEDBACK
/// ticket; Not really opens Contact NYTO with Feedback pre-selected.
///
/// There's no store-review hook in the app yet, so Yes doesn't pretend to
/// open one.
Future<void> showRateAppSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => _RateAppSheet(hostContext: context),
  );
}

class _RateAppSheet extends StatefulWidget {
  const _RateAppSheet({required this.hostContext});

  /// The page behind the sheet — used for follow-ups after the sheet closes.
  final BuildContext hostContext;

  @override
  State<_RateAppSheet> createState() => _RateAppSheetState();
}

class _RateAppSheetState extends State<_RateAppSheet> {
  bool _sending = false;

  Future<void> _yes() async {
    setState(() => _sending = true);
    try {
      await supportApi.createTicket(
        subject: 'Positive app feedback',
        category: 'FEEDBACK',
        message: 'Guest tapped Yes on "Enjoying NYTO?" in the app.',
      );
    } catch (_) {
      // A thank-you that didn't reach ops isn't worth an error for the guest.
    }
    if (!mounted) return;
    Navigator.pop(context);
    final host = widget.hostContext;
    if (host.mounted) showNytoToast(host, 'Thank you. That means a lot.');
  }

  Future<void> _notReally() async {
    Navigator.pop(context);
    final host = widget.hostContext;
    if (!host.mounted) return;
    await showOpenTicketSheet(
      host,
      category: 'FEEDBACK',
      subject: 'How NYTO could be better',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        NytoSpace.xl,
        NytoSpace.xs,
        NytoSpace.xl,
        NytoSpace.xl + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: NytoIconTile(
              icon: Icons.favorite_rounded,
              size: 56,
              accent: true,
            ),
          ),
          const SizedBox(height: NytoSpace.lg),
          Semantics(
            header: true,
            child: Text(
              'Enjoying NYTO?',
              textAlign: TextAlign.center,
              style: NytoText.title2,
            ),
          ),
          const SizedBox(height: NytoSpace.xs),
          Text(
            'An honest answer helps us set better tables.',
            textAlign: TextAlign.center,
            style: NytoText.callout,
          ),
          const SizedBox(height: NytoSpace.xl),
          NytoButton(
            label: 'Yes, I am',
            loading: _sending,
            onPressed: _yes,
          ),
          const SizedBox(height: NytoSpace.sm),
          NytoButton.secondary(
            label: 'Not really',
            onPressed: _sending ? null : _notReally,
          ),
        ],
      ),
    );
  }
}
