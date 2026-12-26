import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/checkout/checkout_screen.dart';
import 'package:nyto_app/features/checkout/data/party_choices.dart';
import 'package:nyto_app/features/checkout/data/plan_hold.dart';
import 'package:nyto_app/features/checkout/data/price_quote.dart';
import 'package:nyto_app/features/checkout/plan_confirmed_screen.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/verification/verify_identity_hub_screen.dart';

/// "How many spots?" — solo, duo, couple or a squad with group offers and an
/// optional private lock. Holding the seats happens on Continue, so browsing
/// options never blocks anyone else's booking.
class PartySizeScreen extends StatefulWidget {
  const PartySizeScreen({super.key, required this.plan});

  final PlanCard plan;

  /// Opens the screen in the design-system theme. Completes when the guest
  /// backs out or the booking flow finishes (see [kCheckoutFlowRoute]).
  static Future<void> open(BuildContext context, PlanCard plan) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: kCheckoutFlowRoute),
        builder: (_) => Theme(
          data: DsTheme.of(Theme.of(context)),
          child: PartySizeScreen(plan: plan),
        ),
      ),
    );
  }

  @override
  State<PartySizeScreen> createState() => _PartySizeScreenState();
}

class _PartySizeScreenState extends State<PartySizeScreen> {
  late final PartyChoices _choices = PartyChoices(widget.plan);
  late PartySelection? _sel = _choices.initial;
  bool _holding = false;
  String? _error;

  PlanCard get _plan => widget.plan;

  PriceQuote _estimate(PartySelection s) =>
      PriceQuote.estimate(unitPrice: _plan.price, seats: s.seats, party: _plan.party, privateHold: s.lockRemaining);

  void _pick(PartySelection s) {
    if (_holding) return;
    HapticFeedback.selectionClick();
    // A lock only applies while it's still possible for the new size.
    final keepLock = s.lockRemaining && _choices.canLock(s);
    setState(() {
      _sel = PartySelection(mode: s.mode, seats: s.seats, lockRemaining: keepLock);
      _error = null;
    });
  }

  Future<void> _continue() async {
    final s = _sel;
    if (s == null || _holding) return;
    setState(() {
      _holding = true;
      _error = null;
    });
    HapticFeedback.mediumImpact();
    try {
      final hold = await planHoldRepository.hold(_plan, s);
      if (!mounted) return;
      setState(() => _holding = false);
      if (hold.needsPayment) {
        await CheckoutScreen.open(context, hold);
      } else {
        HapticFeedback.heavyImpact();
        await PlanConfirmedScreen.open(context, hold: hold, checkInCode: hold.checkInCode);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _holding = false);
      if (e.statusCode == 403 && e.message.toLowerCase().contains('verif')) {
        final verified = await openVerificationGate(
          context,
          reason: 'Everyone at a NYTO plan is verified. It takes about two minutes, once.',
        );
        if (verified && mounted) unawaited(_continue());
        return;
      }
      setState(() => _error = e.message);
    } on TimeoutException {
      _failed('NYTO is taking too long to answer. Please try again.');
    } catch (_) {
      _failed('We couldn’t reach NYTO. Check your connection and try again.');
    }
  }

  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _holding = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _sel;
    final modes = _choices.modes;
    return Scaffold(
      backgroundColor: DsColors.canvas,
      body: Column(
        children: [
          DsTopBar(title: 'Book your spot', subtitle: ExploreFormat.when(_plan.startsAt)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 22, DsSpace.gutter, 28),
              children: [
                Text(modes.length == 1 && modes.first == PartyMode.solo ? 'Your spot' : 'How many spots?', style: DsText.title1),
                const SizedBox(height: 6),
                Text(_intro, style: DsText.callout),
                const SizedBox(height: 18),
                _PlanSummary(plan: _plan),
                const SizedBox(height: 18),
                if (modes.isEmpty)
                  _Banner(
                    icon: LucideIcons.info,
                    color: DsColors.amberDeep,
                    background: DsColors.amberSoft,
                    title: 'No spots left right now',
                    body: 'This plan just filled up. Spots free up when someone cancels.',
                  )
                else
                  for (final mode in modes) ...[
                    if (mode == PartyMode.squad)
                      _SquadOption(
                        choices: _choices,
                        selection: s?.mode == PartyMode.squad ? s! : _choices.select(PartyMode.squad),
                        selected: s?.mode == PartyMode.squad,
                        estimate: _estimate,
                        onChanged: _pick,
                      )
                    else
                      _ModeOption(
                        mode: mode,
                        seats: _choices.seatsFor(mode),
                        selected: s?.mode == mode,
                        price: _estimate(_choices.select(mode)),
                        onTap: () => _pick(_choices.select(mode)),
                      ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
          ),
          // Pinned above the button, so a refusal is seen where the tap happened.
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: _error == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 0, DsSpace.gutter, 10),
                    child: _Banner(
                      icon: LucideIcons.circleAlert,
                      color: DsColors.danger,
                      background: DsColors.dangerSoft,
                      title: (s?.seats ?? 1) == 1 ? "We couldn’t hold your spot" : "We couldn’t hold your spots",
                      body: _error!,
                      onClose: () => setState(() => _error = null),
                    ),
                  ),
          ),
          DsActionBar(
            leading: s == null ? null : _TotalSummary(quote: _estimate(s)),
            action: DsButton(
              _plan.isFree ? ((s?.seats ?? 1) == 1 ? 'Confirm spot' : 'Confirm spots') : 'Continue to checkout',
              style: DsButtonStyle.brand,
              size: DsButtonSize.md,
              trailingIcon: LucideIcons.arrowRight,
              loading: _holding,
              onTap: s == null ? null : _continue,
            ),
          ),
        ],
      ),
    );
  }

  String get _intro => switch (_plan.party.style) {
    PartyStyle.couple => 'Couples plans are booked one couple at a time.',
    PartyStyle.solo => 'This plan is booked one spot at a time, so everyone arrives on equal footing.',
    PartyStyle.open => _plan.isFree ? 'Come solo or bring friends.' : 'Come solo, bring a friend, or book for your whole group.',
  };
}

// ── Pieces ─────────────────────────────────────────────────────────────────

class _PlanSummary extends StatelessWidget {
  const _PlanSummary({required this.plan});

  final PlanCard plan;

  @override
  Widget build(BuildContext context) {
    return DsCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(DsRadius.sm),
            child: SizedBox.square(dimension: 58, child: DsPhoto(plan.photo, category: plan.category)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.badge, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(plan.category.text)),
                const SizedBox(height: 2),
                Text(plan.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.headline),
                const SizedBox(height: 2),
                Text('${plan.venueName} · ${plan.area ?? plan.city}', maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A selectable card row with the shared selected styling.
class _OptionShell extends StatelessWidget {
  const _OptionShell({required this.selected, required this.onTap, required this.child, this.accent = DsColors.terracotta});

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.985,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? Color.alphaBlend(accent.withValues(alpha: 0.07), DsColors.card) : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.md),
            border: Border.all(color: selected ? accent : DsColors.border, width: selected ? 1.5 : 1),
            boxShadow: selected ? null : DsShadow.xs,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({required this.mode, required this.seats, required this.selected, required this.price, required this.onTap});

  final PartyMode mode;
  final int seats;
  final bool selected;
  final PriceQuote price;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, line) = switch (mode) {
      PartyMode.solo => (LucideIcons.user, 'Just you · matched with the group'),
      PartyMode.duo => (LucideIcons.usersRound, 'You and a friend · seated together'),
      PartyMode.couple => (LucideIcons.heart, 'One couple · 2 spots together'),
      PartyMode.squad => (LucideIcons.users, ''),
    };
    return _OptionShell(
      selected: selected,
      onTap: onTap,
      child: Row(
        children: [
          DsSelectDot(selected: selected),
          const SizedBox(width: 14),
          Icon(icon, size: 20, color: selected ? DsColors.terracotta : DsColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mode.label, style: DsText.headline),
                const SizedBox(height: 2),
                Text(line, style: DsText.caption),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(price.isFree ? 'Free' : NytoFormat.inr(price.afterOffer), style: DsText.label.copyWith(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _SquadOption extends StatelessWidget {
  const _SquadOption({
    required this.choices,
    required this.selection,
    required this.selected,
    required this.estimate,
    required this.onChanged,
  });

  final PartyChoices choices;
  final PartySelection selection;
  final bool selected;
  final PriceQuote Function(PartySelection) estimate;
  final ValueChanged<PartySelection> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = selection;
    final q = estimate(s);
    final next = choices.nextOffer(s.seats);
    final canLock = choices.canLock(s);
    final plan = choices.plan;

    void setSeats(int n) => onChanged(PartySelection(mode: PartyMode.squad, seats: n, lockRemaining: s.lockRemaining));

    return _OptionShell(
      selected: selected,
      accent: DsColors.emerald,
      onTap: () => onChanged(s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DsSelectDot(selected: selected, color: DsColors.emerald),
              const SizedBox(width: 14),
              Icon(LucideIcons.users, size: 20, color: selected ? DsColors.emeraldDeep : DsColors.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Squad', style: DsText.headline),
                    const SizedBox(height: 2),
                    Text('${PartyChoices.squadMin} to ${choices.squadMax} people', style: DsText.caption),
                  ],
                ),
              ),
              _Stepper(value: s.seats, min: PartyChoices.squadMin, max: choices.squadMax, onChanged: setSeats),
            ],
          ),
          if (q.discountPct > 0 || next != null) ...[
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: q.discountPct > 0
                  ? DsBadge(
                      key: ValueKey(q.discountPct),
                      selected
                          ? '★ ${q.discountPct}% ${q.discountPct >= 15 ? 'full crew' : 'squad'} offer applied'
                          : '★ ${q.discountPct}% off as a ${q.discountPct >= 15 ? 'full crew' : 'squad'}',
                      color: DsColors.emerald,
                    )
                  : Text(key: ValueKey(next), 'Add ${next!.more} more for ${next.pct}% off', style: DsText.labelSm.c(DsColors.emeraldDeep)),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.lockRemaining
                      ? 'Private group of ${s.seats} · no strangers matched'
                      : s.seats >= plan.spotsLeft
                      ? (plan.taken == 0 ? 'Your group fills every spot' : 'Your group takes the last ${s.seats} spots')
                      : '${s.seats} of ${plan.spotsLeft} spots · others can still join',
                  style: DsText.caption.c(DsColors.ink2),
                ),
              ),
              if (q.discount > 0) ...[
                Text(NytoFormat.inr(q.subtotal), style: DsText.caption.copyWith(decoration: TextDecoration.lineThrough)),
                const SizedBox(width: 6),
              ],
              if (!q.isFree) Text(NytoFormat.inr(q.afterOffer), style: DsText.label.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
          if (canLock || s.lockRemaining) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 6),
            MergeSemantics(
              child: Row(
                children: [
                  Icon(LucideIcons.lockKeyhole, size: 18, color: DsColors.emeraldDeep),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Keep the plan to yourselves', style: DsText.labelSm.copyWith(fontWeight: FontWeight.w800)),
                        Text(
                          'Close the other ${choices.lockedSeatsFor(PartySelection(mode: PartyMode.squad, seats: s.seats, lockRemaining: true))} '
                          'spots so no one else joins · ${NytoFormat.inr(plan.party.privateHoldFee)}',
                          style: DsText.micro.c(DsColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: s.lockRemaining,
                    onChanged: canLock ? (v) => onChanged(PartySelection(mode: PartyMode.squad, seats: s.seats, lockRemaining: v)) : null,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.min, required this.max, required this.onChanged});

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String label, int? to) => Semantics(
      button: true,
      label: label,
      enabled: to != null,
      child: NytoPressable(
        onTap: to == null ? null : () => onChanged(to),
        scale: 0.9,
        child: SizedBox.square(dimension: 34, child: Icon(icon, size: 17, color: to == null ? DsColors.faint : DsColors.ink)),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: DsColors.card,
        borderRadius: BorderRadius.circular(DsRadius.sm),
        border: Border.all(color: DsColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(LucideIcons.minus, 'One fewer person', value > min ? value - 1 : null),
          SizedBox(
            width: 26,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Text('$value', key: ValueKey(value), textAlign: TextAlign.center, style: DsText.headline),
            ),
          ),
          button(LucideIcons.plus, 'One more person', value < max ? value + 1 : null),
        ],
      ),
    );
  }
}

class _TotalSummary extends StatelessWidget {
  const _TotalSummary({required this.quote});

  final PriceQuote quote;

  @override
  Widget build(BuildContext context) {
    final seats = quote.seats == 1 ? '1 spot' : '${quote.seats} spots';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(quote.isFree ? 'Free' : NytoFormat.inr(quote.total), style: DsText.price),
        const SizedBox(height: 2),
        Text(
          quote.isFree
              ? seats
              : quote.discount > 0
              ? 'You save ${NytoFormat.inr(quote.discount)}'
              : '$seats · incl. GST',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DsText.micro.c(quote.discount > 0 ? DsColors.emeraldDeep : DsColors.muted),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.background, required this.title, required this.body, this.onClose});

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String body;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(DsRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: DsText.labelSm.copyWith(fontWeight: FontWeight.w800, color: color),
                ),
                const SizedBox(height: 2),
                Text(body, style: DsText.caption.c(color)),
              ],
            ),
          ),
          if (onClose != null) DsIconButton(LucideIcons.x, size: 28, filled: false, tooltip: 'Dismiss', onTap: onClose!),
        ],
      ),
    );
  }
}
