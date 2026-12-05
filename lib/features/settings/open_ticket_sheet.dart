import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

/// Contact NYTO → live `POST /support` (a guest SupportTicket).
///
/// [category] pre-selects one of BOOKING, PAYMENT, DOOR, NIGHT, FEEDBACK,
/// OTHER. API errors are shown verbatim; success is a real confirmation with
/// the ticket reference.
Future<void> showOpenTicketSheet(
  BuildContext context, {
  String category = 'OTHER',
  String? subject,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => _OpenTicketSheet(
      initialCategory: category,
      initialSubject: subject,
    ),
  );
}

class _OpenTicketSheet extends StatefulWidget {
  const _OpenTicketSheet({required this.initialCategory, this.initialSubject});

  final String initialCategory;
  final String? initialSubject;

  @override
  State<_OpenTicketSheet> createState() => _OpenTicketSheetState();
}

class _OpenTicketSheetState extends State<_OpenTicketSheet> {
  late final _subject = TextEditingController(text: widget.initialSubject);
  final _message = TextEditingController();
  late String _category = _categories.any((c) => c.$1 == widget.initialCategory)
      ? widget.initialCategory
      : 'OTHER';
  bool _busy = false;
  String? _error;
  bool _subjectMissing = false;
  bool _messageMissing = false;

  /// Set once the ticket exists — swaps the form for the success view.
  String? _reference;

  static const _categories = <(String, String, IconData)>[
    ('BOOKING', 'Booking', Icons.event_seat_outlined),
    ('PAYMENT', 'Payment', Icons.payments_outlined),
    ('DOOR', 'Check-in', Icons.qr_code_2_rounded),
    ('NIGHT', 'The night', Icons.restaurant_outlined),
    ('FEEDBACK', 'Feedback', Icons.lightbulb_outline_rounded),
    ('OTHER', 'Something else', Icons.more_horiz_rounded),
  ];

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final subject = _subject.text.trim();
    final message = _message.text.trim();
    setState(() {
      _subjectMissing = subject.isEmpty;
      _messageMissing = message.isEmpty;
      _error = null;
    });
    if (subject.isEmpty || message.isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final json = await supportApi.createTicket(
        subject: subject,
        category: _category,
        message: message,
      );
      if (!mounted) return;
      final ticket = json['ticket'];
      final id = ticket is Map ? '${ticket['id'] ?? ''}' : '';
      HapticFeedback.mediumImpact();
      setState(() {
        _busy = false;
        _reference = id.length >= 6
            ? id.substring(id.length - 6).toUpperCase()
            : (id.isEmpty ? '' : id.toUpperCase());
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = err.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // Keyboard when open, otherwise the system navigation bar.
    final inset = mq.viewInsets.bottom > mq.viewPadding.bottom
        ? mq.viewInsets.bottom
        : mq.viewPadding.bottom;
    return AnimatedPadding(
      duration: settingsMotion(context, const Duration(milliseconds: 180)),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: inset),
      child: AnimatedSwitcher(
        duration: settingsMotion(context, const Duration(milliseconds: 220)),
        switchInCurve: Curves.easeOutCubic,
        child: _reference != null
            ? _SentView(
                key: const ValueKey('sent'),
                reference: _reference!,
                onDone: () => Navigator.of(context).pop(),
              )
            : _buildForm(),
      ),
    );
  }

  Widget _buildForm() {
    return SingleChildScrollView(
      key: const ValueKey('form'),
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.xl,
        0,
        NytoSpace.xl,
        NytoSpace.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text('Contact NYTO', style: NytoText.title2),
          ),
          const SizedBox(height: NytoSpace.xs),
          Text(
            'Tell us what’s going on. A person on the NYTO team reads every '
            'message.',
            style: NytoText.callout,
          ),
          const SizedBox(height: NytoSpace.xl),
          Text('What’s it about?', style: NytoText.label),
          const SizedBox(height: 10),
          Wrap(
            spacing: NytoSpace.xs,
            runSpacing: NytoSpace.xs,
            children: [
              for (final c in _categories)
                NytoChip(
                  label: c.$2,
                  icon: c.$3,
                  selected: _category == c.$1,
                  onTap: _busy ? null : () => setState(() => _category = c.$1),
                ),
            ],
          ),
          const SizedBox(height: NytoSpace.xl),
          TextField(
            controller: _subject,
            enabled: !_busy,
            maxLength: 160,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            style: NytoText.body,
            onChanged: (_) {
              if (_subjectMissing) setState(() => _subjectMissing = false);
            },
            decoration: InputDecoration(
              labelText: 'Subject',
              hintText: 'A few words',
              counterText: '',
              errorText: _subjectMissing ? 'Add a subject.' : null,
            ),
          ),
          const SizedBox(height: NytoSpace.sm),
          TextField(
            controller: _message,
            enabled: !_busy,
            minLines: 4,
            maxLines: 8,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            style: NytoText.body,
            onChanged: (_) {
              if (_messageMissing) setState(() => _messageMissing = false);
            },
            decoration: InputDecoration(
              labelText: 'Details',
              hintText: 'What happened, and when?',
              alignLabelWithHint: true,
              errorText: _messageMissing ? 'Tell us a little more.' : null,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: NytoSpace.sm),
            NytoErrorBanner(
              title: 'Message not sent',
              message: _error!,
              onDismiss: () => setState(() => _error = null),
            ),
          ],
          const SizedBox(height: NytoSpace.lg),
          NytoButton(
            label: _busy ? 'Sending' : 'Send message',
            loading: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _SentView extends StatelessWidget {
  const _SentView({super.key, required this.reference, required this.onDone});

  final String reference;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.xl,
        NytoSpace.xs,
        NytoSpace.xl,
        NytoSpace.xl,
      ),
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: NytoColors.ctaTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 32,
                color: NytoColors.cta,
              ),
            ),
            const SizedBox(height: NytoSpace.lg),
            Text(
              'Message sent',
              textAlign: TextAlign.center,
              style: NytoText.title2,
            ),
            const SizedBox(height: NytoSpace.xs),
            Text(
              'The NYTO team has it and will get back to you.',
              textAlign: TextAlign.center,
              style: NytoText.callout,
            ),
            if (reference.isNotEmpty) ...[
              const SizedBox(height: NytoSpace.lg),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: NytoSpace.md,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: NytoColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(NytoRadius.sm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Reference', style: NytoText.footnote),
                    const SizedBox(width: 10),
                    Text(reference, style: NytoText.mono),
                  ],
                ),
              ),
            ],
            const SizedBox(height: NytoSpace.xl),
            NytoButton(label: 'Done', onPressed: onDone),
          ],
        ),
      ),
    );
  }
}
