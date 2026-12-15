import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/checkout/data/plan_hold.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

/// Route name shared by every screen of the booking flow (party size,
/// checkout), so the confirmation can clear them all in one step and "Done"
/// lands back on the plan.
const kCheckoutFlowRoute = 'nyto/checkout-flow';

/// "You're going!" — the booking is confirmed. Shows the entry pass the venue
/// scans, what was paid, and lets the guest bring their crew.
class PlanConfirmedScreen extends StatefulWidget {
  const PlanConfirmedScreen({super.key, required this.hold, this.checkInCode});

  final PlanHold hold;
  final String? checkInCode;

  /// Replaces the booking-flow screens beneath it.
  static Future<void> open(BuildContext context, {required PlanHold hold, String? checkInCode}) {
    return Navigator.of(context).pushAndRemoveUntil<void>(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, __, ___) => Theme(
          data: DsTheme.of(Theme.of(context)),
          child: PlanConfirmedScreen(hold: hold, checkInCode: checkInCode),
        ),
        transitionsBuilder: (_, a, __, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: child,
        ),
      ),
      (route) => route.settings.name != kCheckoutFlowRoute,
    );
  }

  @override
  State<PlanConfirmedScreen> createState() => _PlanConfirmedScreenState();
}

class _PlanConfirmedScreenState extends State<PlanConfirmedScreen> with SingleTickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _share() {
    final p = widget.hold.plan;
    final seats = widget.hold.selection.seats;
    SharePlus.instance.share(
      ShareParams(
        text:
            'I’ve booked ${seats == 1 ? 'a spot' : '$seats spots'} for ${p.title} '
            '· ${ExploreFormat.when(p.startsAt)} · ${p.whereLine(', ')}. See you there! Find it on NYTO.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hold = widget.hold;
    final p = hold.plan;
    final seats = hold.selection.seats;
    final code = widget.checkInCode;
    final pad = MediaQuery.paddingOf(context);

    Widget rise(double from, Widget child) => FadeTransition(
      opacity: CurvedAnimation(
        parent: _intro,
        curve: Interval(from, (from + 0.45).clamp(0, 1), curve: Curves.easeOut),
      ),
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _intro,
            curve: Interval(from, (from + 0.5).clamp(0, 1), curve: Curves.easeOutCubic),
          ),
        ),
        child: child,
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: DsSystemUi.onLight,
      child: Scaffold(
        backgroundColor: DsColors.canvas,
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(DsSpace.gutter, pad.top + 28, DsSpace.gutter, 24),
                children: [
                  Center(
                    child: ScaleTransition(
                      scale: CurvedAnimation(
                        parent: _intro,
                        curve: const Interval(0, 0.55, curve: Curves.elasticOut),
                      ),
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          gradient: DsGradients.brand,
                          shape: BoxShape.circle,
                          boxShadow: DsShadow.glow(DsColors.terracotta),
                        ),
                        child: const Icon(LucideIcons.check, color: Colors.white, size: 38),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  NytoRiseText('You’re going!', textAlign: TextAlign.center, style: DsText.hero, delay: const Duration(milliseconds: 220)),
                  const SizedBox(height: 6),
                  rise(
                    0.2,
                    Text(
                      '${seats == 1 ? '1 spot' : '$seats spots'} · ${ExploreFormat.when(p.startsAt)}',
                      textAlign: TextAlign.center,
                      style: DsText.callout,
                    ),
                  ),
                  const SizedBox(height: 24),
                  rise(0.3, _EntryPass(hold: hold, code: code)),
                  const SizedBox(height: 14),
                  if (seats > 1)
                    rise(
                      0.4,
                      DsCard(
                        color: DsColors.violetSoft,
                        borderColor: DsColors.violet.withValues(alpha: 0.2),
                        shadow: null,
                        child: Row(
                          children: [
                            const Icon(LucideIcons.userPlus, color: DsColors.violet, size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Bring your crew', style: DsText.headline),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Send them the plan. Your ${seats - 1} extra ${seats == 2 ? 'spot is' : 'spots are'} held under your name.',
                                    style: DsText.caption,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            DsButton('Share', style: DsButtonStyle.soft, size: DsButtonSize.sm, icon: LucideIcons.share2, onTap: _share),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(DsSpace.gutter, 12, DsSpace.gutter, 12 + pad.bottom),
              child: Row(
                children: [
                  if (seats == 1) ...[DsIconButton(LucideIcons.share2, tooltip: 'Share plan', onTap: _share), const SizedBox(width: 12)],
                  Expanded(
                    child: DsButton('Done', style: DsButtonStyle.ink, expand: true, onTap: () => Navigator.of(context).pop()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryPass extends StatelessWidget {
  const _EntryPass({required this.hold, required this.code});

  final PlanHold hold;
  final String? code;

  @override
  Widget build(BuildContext context) {
    final p = hold.plan;
    final q = hold.quote;
    final code = this.code;
    return DsCard(
      padding: EdgeInsets.zero,
      clip: true,
      shadow: DsShadow.card,
      child: Column(
        children: [
          SizedBox(
            height: 112,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DsPhoto(p.photo, category: p.category),
                const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photo)),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.title4.c(Colors.white)),
                      Text(
                        p.whereLine(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.caption.c(Colors.white.withValues(alpha: 0.85)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: code == null
                ? Row(
                    children: [
                      const Icon(LucideIcons.ticket, color: DsColors.terracotta),
                      const SizedBox(width: 12),
                      Expanded(child: Text('Your entry pass is in Passes, ready before the plan starts.', style: DsText.callout)),
                    ],
                  )
                : Row(
                    children: [
                      Semantics(
                        label: 'Entry QR code',
                        image: true,
                        child: QrImageView(
                          data: code,
                          size: 104,
                          padding: EdgeInsets.zero,
                          eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: DsColors.ink),
                          dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: DsColors.ink),
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ENTRY PASS', style: DsText.eyebrow.c(DsColors.terracotta)),
                            const SizedBox(height: 4),
                            // One line at any width: the door reads it as a single code.
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: SelectableText(code, maxLines: 1, style: DsText.title2.copyWith(letterSpacing: 2)),
                            ),
                            const SizedBox(height: 4),
                            Text('Show this at the door', style: DsText.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Text(q.isFree ? 'Free plan' : 'Paid', style: DsText.callout),
                const Spacer(),
                if (q.discount > 0) ...[DsBadge('${q.discountPct}% off', color: DsColors.emerald), const SizedBox(width: 8)],
                Text(q.isFree ? 'Free' : NytoFormat.inr(q.total), style: DsText.label.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
