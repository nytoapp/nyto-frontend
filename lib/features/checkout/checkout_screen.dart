import 'dart:async';
import 'data/cancel_promise.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/checkout/data/payment_gateway.dart';
import 'package:nyto_app/features/checkout/data/plan_hold.dart';
import 'package:nyto_app/features/checkout/data/price_quote.dart';
import 'package:nyto_app/features/checkout/plan_confirmed_screen.dart';
import 'package:nyto_app/features/explore/explore_format.dart';

/// "Confirm and pay." The seats are already held; this screen shows the
/// server's exact quote, a live hold countdown, and takes payment.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.hold});

  final PlanHold hold;

  static Future<void> open(BuildContext context, PlanHold hold) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: kCheckoutFlowRoute),
        builder: (_) => Theme(
          data: DsTheme.of(Theme.of(context)),
          child: CheckoutScreen(hold: hold),
        ),
      ),
    );
  }

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _gateway = PaymentGateway();
  final _scroll = ScrollController();
  bool _paying = false;
  bool _paid = false;
  PaymentFailure? _failure;

  PlanHold get _hold => widget.hold;

  @override
  void dispose() {
    _gateway.dispose();
    _scroll.dispose();
    // Walking away gives the seats straight back to everyone else.
    if (!_paid) unawaited(planHoldRepository.release(_hold));
    super.dispose();
  }

  Future<void> _pay() async {
    if (_paying || _expired) return;
    setState(() {
      _paying = true;
      _failure = null;
    });
    HapticFeedback.mediumImpact();
    try {
      final code = await _gateway.pay(_hold);
      if (!mounted) return;
      _paid = true;
      HapticFeedback.heavyImpact();
      await PlanConfirmedScreen.open(context, hold: _hold, checkInCode: code);
    } on PaymentFailure catch (f) {
      _fail(f);
    } on ApiException catch (e) {
      _fail(PaymentFailure(e.message));
    } catch (_) {
      _fail(const PaymentFailure('We couldn’t reach NYTO. Your spots are still held; please try again.'));
    }
  }

  void _fail(PaymentFailure f) {
    if (!mounted) return;
    if (!f.cancelled) HapticFeedback.vibrate();
    setState(() {
      _paying = false;
      _failure = f;
    });
    // Bring the explanation into view: it renders below the fold on small phones.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      }
    });
  }

  bool get _expired {
    final at = _hold.expiresAt;
    return at != null && !DateTime.now().isBefore(at);
  }

  Future<bool> _confirmLeave() async {
    if (_paid) return true;
    final n = _hold.selection.seats;
    final leave = await showDsSheet<bool>(
      context,
      title: 'Leave checkout?',
      subtitle: 'Your ${n == 1 ? 'spot' : '$n spots'} will be released for others to book.',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsButton(
            n == 1 ? 'Keep my spot' : 'Keep my spots',
            style: DsButtonStyle.ink,
            expand: true,
            onTap: () => Navigator.of(ctx).pop(false),
          ),
          const SizedBox(height: 10),
          DsButton('Leave', style: DsButtonStyle.outline, expand: true, onTap: () => Navigator.of(ctx).pop(true)),
        ],
      ),
    );
    return leave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final q = _hold.quote;
    final plan = _hold.plan;
    return PopScope(
      canPop: _paid,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _paying) return;
        // Navigator.pop is not intercepted by PopScope, so this always leaves.
        if (await _confirmLeave() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: DsColors.canvas,
        body: Column(
          children: [
            DsTopBar(
              titleWidget: Center(
                child: _HoldTimer(expiresAt: _hold.expiresAt, plural: _hold.selection.seats > 1, onExpired: () => setState(() {})),
              ),
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 22, DsSpace.gutter, 28),
                children: [
                  Text('CHECKOUT', style: DsText.eyebrow.c(DsColors.terracotta)),
                  const SizedBox(height: 4),
                  Text('Confirm and pay.', style: DsText.title1),
                  const SizedBox(height: 6),
                  Text(
                    _hold.selection.seats > 1
                        ? 'Your spots and the group chat unlock the moment you pay.'
                        : 'Your spot and the group chat unlock the moment you pay.',
                    style: DsText.callout,
                  ),
                  const SizedBox(height: 20),
                  DsCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(DsRadius.sm),
                                child: SizedBox.square(dimension: 52, child: DsPhoto(plan.photo, category: plan.category)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(plan.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.headline),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${ExploreFormat.when(plan.startsAt)} · ${plan.area ?? plan.city}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: DsText.caption,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: _Breakdown(quote: q, lockedSeats: _hold.selection.lockRemaining),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _Assurance(
                    icon: LucideIcons.shieldCheck,
                    color: DsColors.emerald,
                    text: 'Minimum crowd guaranteed, or a 100% refund.',
                  ),
                  _Assurance(
                    icon: LucideIcons.clock,
                    color: DsColors.cobalt,
                    text: cancelPromise(startsAt: _hold.plan.startsAt, isFree: _hold.quote.isFree),
                  ),
                  if (_hold.selection.seats > 1)
                    const _Assurance(
                      icon: LucideIcons.userPlus,
                      color: DsColors.violet,
                      text: 'Share the plan with your crew right after you pay.',
                    ),
                  if (_failure case final f?) ...[
                    const SizedBox(height: 14),
                    _FailureBanner(failure: f, onClose: () => setState(() => _failure = null)),
                  ],
                  if (_expired) ...[
                    const SizedBox(height: 14),
                    const _FailureBanner(
                      failure: PaymentFailure('Your hold ran out and the spots were released. Go back to pick them again.'),
                    ),
                  ],
                ],
              ),
            ),
            DsActionBar(
              action: DsButton(
                _expired
                    ? 'Hold expired'
                    : q.isFree
                    ? 'Confirm'
                    : 'Pay ${NytoFormat.inr(q.total)}',
                style: DsButtonStyle.brand,
                icon: LucideIcons.lock,
                expand: true,
                loading: _paying,
                onTap: _expired ? null : _pay,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.quote, required this.lockedSeats});

  final PriceQuote quote;
  final bool lockedSeats;

  @override
  Widget build(BuildContext context) {
    final q = quote;
    Widget line(String label, String value, {Color? color, bool bold = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: DsText.callout.c(color ?? DsColors.ink2))),
          Text(value, style: (bold ? DsText.label.copyWith(fontWeight: FontWeight.w800) : DsText.callout).c(color ?? DsColors.ink)),
        ],
      ),
    );
    return Column(
      children: [
        line('${NytoFormat.inr(q.unitPrice)} × ${q.seats}', NytoFormat.inr(q.subtotal)),
        if (q.discount > 0)
          line('Group offer (${q.discountPct}% off)', '−${NytoFormat.inr(q.discount)}', color: DsColors.emeraldDeep, bold: true),
        if (q.holdFee > 0) line('Private group', NytoFormat.inr(q.holdFee)),
        line('GST (5%)', NytoFormat.inr(q.gst), color: DsColors.muted),
        const Padding(padding: EdgeInsets.only(top: 2, bottom: 10), child: Divider(height: 1)),
        Row(
          children: [
            Expanded(child: Text('Total', style: DsText.headline)),
            Text(NytoFormat.inr(q.total), style: DsText.price),
          ],
        ),
      ],
    );
  }
}

/// "Seat held · 09:42". Turns amber in the last two minutes.
class _HoldTimer extends StatefulWidget {
  const _HoldTimer({required this.expiresAt, required this.plural, required this.onExpired});

  final bool plural;

  final DateTime? expiresAt;
  final VoidCallback onExpired;

  @override
  State<_HoldTimer> createState() => _HoldTimerState();
}

class _HoldTimerState extends State<_HoldTimer> {
  Timer? _tick;

  String get _what => widget.plural ? 'Spots' : 'Spot';

  @override
  void initState() {
    super.initState();
    if (widget.expiresAt != null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() {});
        if (_left == Duration.zero) {
          _tick?.cancel();
          widget.onExpired();
        }
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Duration get _left {
    final d = widget.expiresAt!.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.expiresAt == null) return Text('$_what held for you', style: DsText.labelSm);
    final left = _left;
    final urgent = left < const Duration(minutes: 2);
    final mm = left.inMinutes.toString().padLeft(2, '0');
    final ss = (left.inSeconds % 60).toString().padLeft(2, '0');
    final (fg, bg) = left == Duration.zero
        ? (DsColors.danger, DsColors.dangerSoft)
        : urgent
        ? (DsColors.amberDeep, DsColors.amberSoft)
        : (DsColors.emeraldDeep, DsColors.emeraldSoft);
    return Semantics(
      liveRegion: urgent,
      label: left == Duration.zero ? 'Hold expired' : '$_what held for $mm minutes $ss seconds',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(DsRadius.pill)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.timer, size: 14, color: fg),
            const SizedBox(width: 6),
            Text(
              left == Duration.zero ? 'Hold expired' : '$_what held · $mm:$ss',
              style: DsText.labelSm.copyWith(fontWeight: FontWeight.w800, color: fg, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Assurance extends StatelessWidget {
  const _Assurance({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: DsText.caption.c(DsColors.ink2))),
        ],
      ),
    );
  }
}

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.failure, this.onClose});

  final PaymentFailure failure;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final soft = failure.cancelled;
    final color = soft ? DsColors.amberDeep : DsColors.danger;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: soft ? DsColors.amberSoft : DsColors.dangerSoft,
        borderRadius: BorderRadius.circular(DsRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(soft ? LucideIcons.info : LucideIcons.circleAlert, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  soft ? 'Payment cancelled' : 'Payment didn’t go through',
                  style: DsText.labelSm.copyWith(fontWeight: FontWeight.w800, color: color),
                ),
                const SizedBox(height: 2),
                Text(failure.message, style: DsText.caption.c(color)),
              ],
            ),
          ),
          if (onClose != null) DsIconButton(LucideIcons.x, size: 28, filled: false, tooltip: 'Dismiss', onTap: onClose!),
        ],
      ),
    );
  }
}
