import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/onboarding/interest_catalog.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';

/// The top of Profile: who you are, at a glance.
///
/// A soft brand aurora behind a large avatar whose ring fills as the profile
/// gets complete, the name in the display face, where you are and your
/// energy, and the one-liner your group reads before a plan. The Personal /
/// Organizer switch and the settings gear sit in the top row.
class ProfileHero extends StatelessWidget {
  const ProfileHero({
    super.key,
    required this.name,
    required this.verified,
    required this.place,
    required this.energy,
    required this.oneLiner,
    required this.strength,
    required this.mode,
    required this.onMode,
    required this.onSettings,
    required this.onEditName,
    required this.onEditOneLiner,
  });

  final String? name;
  final bool verified;
  final String place;
  final String? energy;
  final String? oneLiner;

  /// 0..1, drawn as the avatar ring.
  final double strength;

  /// 0 = Personal, 1 = Organizer.
  final int mode;
  final ValueChanged<int> onMode;
  final VoidCallback onSettings;
  final VoidCallback onEditName;
  final VoidCallback onEditOneLiner;

  @override
  Widget build(BuildContext context) {
    final initial = (name == null || name!.isEmpty) ? '?' : name!.characters.first.toUpperCase();
    return Stack(
      children: [
        const Positioned.fill(child: IgnorePointer(child: _Aurora())),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            children: [
              Row(
                children: [
                  _ModeSwitch(mode: mode, onChanged: onMode),
                  const Spacer(),
                  _RoundButton(icon: LucideIcons.settings, label: 'Settings', onTap: onSettings),
                ],
              ),
              if (mode == 0) ...[
                const SizedBox(height: 22),
                _Avatar(initial: initial, strength: strength, verified: verified, onTap: onEditName),
                const SizedBox(height: 16),
                Semantics(
                  button: true,
                  label: name == null ? 'Add your name' : 'Edit name, $name',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: onEditName,
                    behavior: HitTestBehavior.opaque,
                    child: Text(
                      name ?? 'Add your name',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.title1.copyWith(fontSize: 32, color: name == null ? DsColors.muted : DsColors.ink),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(LucideIcons.mapPin, size: 14, color: DsColors.muted),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                    ),
                    if (energy != null) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Container(
                          width: 3,
                          height: 3,
                          decoration: BoxDecoration(color: DsColors.faint, shape: BoxShape.circle),
                        ),
                      ),
                      Text(energy!, style: DsText.caption.c(DsColors.terracotta).copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                _OneLiner(text: oneLiner, onTap: onEditOneLiner),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Two soft brand glows behind the hero. Low alpha, so it reads on both the
/// light and the dark canvas.
class _Aurora extends StatelessWidget {
  const _Aurora();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned(top: -120, left: -90, child: _Glow(size: 320, color: DsColors.terracotta)),
      const Positioned(top: -60, right: -110, child: _Glow(size: 300, color: DsColors.violet)),
      // Melts the glow into the canvas under the status bar: no hard edge.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: 90,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [DsColors.canvas, DsColors.canvas.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    ],
  );
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)]),
    ),
  );
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final int mode;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(int i, String label, IconData icon) {
      final on = mode == i;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () {
            if (on) return;
            HapticFeedback.selectionClick();
            onChanged(i);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(color: on ? DsColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(DsRadius.pill)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: on ? DsColors.onInk : DsColors.muted),
                const SizedBox(width: 6),
                Text(label, style: DsText.labelSm.c(on ? DsColors.onInk : DsColors.muted)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: DsColors.card.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(DsRadius.pill),
        border: Border.all(color: DsColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [seg(0, 'You', LucideIcons.userRound), seg(1, 'Organizer', LucideIcons.layoutDashboard)],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: NytoPressable(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      scale: 0.92,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: DsColors.card.withValues(alpha: 0.8),
          shape: BoxShape.circle,
          border: Border.all(color: DsColors.border),
        ),
        child: Icon(icon, size: 20, color: DsColors.ink),
      ),
    ),
  );
}

/// Large avatar with a ring that fills as the profile gets complete.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.initial, required this.strength, required this.verified, required this.onTap});

  final String initial;
  final double strength;
  final bool verified;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Profile ${(strength * 100).round()} percent complete${verified ? ', verified' : ''}',
    child: GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 124,
        height: 124,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: strength),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => CustomPaint(size: const Size.square(124), painter: _RingPainter(v, DsColors.border)),
            ),
            Container(
              width: 102,
              height: 102,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: DsGradients.brandWide,
                boxShadow: DsShadow.glow(DsColors.magenta),
              ),
              child: Text(initial, style: DsText.title1.copyWith(fontSize: 46, color: Colors.white, height: 1)),
            ),
            if (verified)
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: DsColors.emerald,
                    shape: BoxShape.circle,
                    border: Border.all(color: DsColors.canvas, width: 3),
                  ),
                  child: const Icon(LucideIcons.check, size: 15, color: Colors.white),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.track);

  final double value;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    canvas.drawArc(
      arc,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (value <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [DsColors.terracotta, DsColors.magenta, DsColors.violet, DsColors.terracotta],
      ).createShader(rect);
    canvas.drawArc(arc, -math.pi / 2, math.pi * 2 * value.clamp(0, 1), false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.track != track;
}

class _OneLiner extends StatelessWidget {
  const _OneLiner({required this.text, required this.onTap});

  final String? text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final has = text != null;
    return Semantics(
      button: true,
      label: has ? 'Your one-liner: $text. Edit' : 'Add a one-liner your group sees',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.98,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: has ? DsColors.card.withValues(alpha: 0.7) : Colors.transparent,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: has ? DsColors.border : DsColors.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(has ? LucideIcons.quote : LucideIcons.plus, size: 16, color: DsColors.terracotta),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  has ? text! : 'Add a line your group sees before the plan',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: has ? DsText.quote.copyWith(fontSize: 16) : DsText.callout,
                ),
              ),
              const SizedBox(width: 10),
              Icon(LucideIcons.pencil, size: 14, color: DsColors.faint),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plans · Streak · Reliability, in the display face.
class ProfileStatsStrip extends StatelessWidget {
  const ProfileStatsStrip({super.key, required this.stats, this.peopleMet});

  /// Null while loading.
  final ProfileStats? stats;

  /// From the passport; null while it loads.
  final int? peopleMet;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final pct = s?.reliabilityPct;
    final divider = VerticalDivider(width: 1, color: DsColors.border);
    return DsCard(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _Stat(value: s == null ? '–' : '${s.outingsAttended}', label: 'Plans', icon: LucideIcons.ticket),
            ),
            divider,
            Expanded(
              child: _Stat(
                value: peopleMet == null ? '–' : '$peopleMet',
                label: 'People met',
                icon: LucideIcons.users,
                accent: DsColors.magenta,
              ),
            ),
            divider,
            Expanded(
              child: _Stat(value: s == null ? '–' : '${s.streak}', label: 'Streak', icon: LucideIcons.flame, accent: DsColors.terracotta),
            ),
            divider,
            Expanded(
              child: _Stat(value: pct == null ? '–' : '$pct%', label: 'Reliable', icon: LucideIcons.shieldCheck, accent: DsColors.emerald),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.icon, this.accent});

  final String value;
  final String label;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value $label',
    excludeSemantics: true,
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: accent ?? DsColors.violet),
            const SizedBox(width: 5),
            Text(value, style: DsText.figure.copyWith(fontSize: 22)),
          ],
        ),
        const SizedBox(height: 4),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption.copyWith(fontSize: 12)),
      ],
    ),
  );
}

/// "Your profile is 50% there" with the single next step to take.
class ProfileStrengthCard extends StatelessWidget {
  const ProfileStrengthCard({super.key, required this.strength, required this.next, required this.icon, required this.onTap});

  final double strength;
  final String next;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pct = (strength * 100).round();
    return Semantics(
      button: true,
      label: 'Profile $pct percent done. Next: $next',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.98,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(DsRadius.lg),
            gradient: LinearGradient(
              colors: [DsColors.terracottaSoft, DsColors.magentaSoft, DsColors.violetSoft],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: DsColors.terracotta.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(size: const Size.square(46), painter: _RingPainter(strength, DsColors.card)),
                    Text('$pct%', style: DsText.micro.copyWith(fontSize: 11.5)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Make it yours', style: DsText.label),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(icon, size: 13, color: DsColors.terracotta),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(next, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption.c(DsColors.ink2)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(gradient: DsGradients.brand, shape: BoxShape.circle),
                child: const Icon(LucideIcons.arrowRight, size: 16, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What you're into, as emoji chips. Tap anywhere to edit.
class ProfileVibe extends StatelessWidget {
  const ProfileVibe({super.key, required this.interests, required this.onEdit});

  final List<String> interests;
  final VoidCallback onEdit;

  static final Map<String, ({String label, String emoji})> _byId = {
    for (final g in interestCatalog)
      for (final i in g.items) i.id: (label: i.label, emoji: i.emoji),
  };

  @override
  Widget build(BuildContext context) {
    final known = [
      for (final id in interests)
        if (_byId[id] case final v?) v,
    ];
    const shown = 8;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileSectionHeader(title: 'Your vibe', action: known.isEmpty ? null : 'Edit', onAction: onEdit),
        const SizedBox(height: 12),
        if (known.isEmpty)
          NytoPressable(
            onTap: onEdit,
            scale: 0.98,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(DsRadius.lg),
                border: Border.all(color: DsColors.borderStrong),
              ),
              child: Row(
                children: [
                  const Text('✨', style: TextStyle(fontSize: 22)),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Pick what you’re into and Explore follows', style: DsText.callout)),
                  Icon(LucideIcons.plus, size: 18, color: DsColors.terracotta),
                ],
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in known.take(shown))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: DsColors.card,
                    borderRadius: BorderRadius.circular(DsRadius.pill),
                    border: Border.all(color: DsColors.border),
                  ),
                  child: Text('${i.emoji}  ${i.label}', style: DsText.labelSm),
                ),
              if (known.length > shown)
                GestureDetector(
                  onTap: onEdit,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(DsRadius.pill)),
                    child: Text('+${known.length - shown} more', style: DsText.labelSm.c(DsColors.muted)),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class ProfileSectionHeader extends StatelessWidget {
  const ProfileSectionHeader({super.key, required this.title, this.action, this.onAction, this.trailing});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  /// A quiet count after the title ("3").
  final String? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Row(
          children: [
            Flexible(
              child: Semantics(header: true, child: Text(title, style: DsText.title3)),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: DsColors.terracottaSoft, borderRadius: BorderRadius.circular(DsRadius.pill)),
                child: Text(trailing!, style: DsText.micro.c(DsColors.terracotta)),
              ),
            ],
          ],
        ),
      ),
      if (action != null && onAction != null)
        GestureDetector(
          onTap: onAction,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Text(action!, style: DsText.labelSm.c(DsColors.terracotta)),
          ),
        ),
    ],
  );
}

/// Three big, tappable shortcuts.
class ProfileQuickActions extends StatelessWidget {
  const ProfileQuickActions({super.key, required this.onHost, required this.onInvite, required this.onHelp});

  final VoidCallback onHost;
  final VoidCallback onInvite;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _Action(icon: LucideIcons.sparkles, label: 'Host a plan', gradient: DsGradients.brandWide, onTap: onHost),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _Action(icon: LucideIcons.userPlus, label: 'Invite friends', tint: DsColors.violet, onTap: onInvite),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _Action(icon: LucideIcons.lifeBuoy, label: 'Get help', tint: DsColors.cobalt, onTap: onHelp),
      ),
    ],
  );
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap, this.gradient, this.tint});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Gradient? gradient;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final filled = gradient != null;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        scale: 0.96,
        child: Container(
          height: 104,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: gradient,
            color: filled ? null : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: filled ? null : Border.all(color: DsColors.border),
            boxShadow: filled ? DsShadow.glow(DsColors.magenta) : DsShadow.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: filled ? Colors.white.withValues(alpha: 0.22) : tint!.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: filled ? Colors.white : tint),
              ),
              Text(label, maxLines: 2, style: DsText.labelSm.c(filled ? Colors.white : DsColors.ink).copyWith(height: 1.15)),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Plans you've been to": every checked-in plan as a photo card, newest
/// first. Replaces the old passport card: same data, read at a glance.
class ProfileMemories extends StatelessWidget {
  const ProfileMemories({super.key, required this.passport});

  /// Null while loading.
  final PlanPassport? passport;

  @override
  Widget build(BuildContext context) {
    final p = passport;
    final stamps = p?.stamps ?? const <PassportStamp>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileSectionHeader(title: 'Plans you’ve been to', trailing: stamps.isEmpty ? null : '${stamps.length}'),
        const SizedBox(height: 4),
        Text(stamps.isEmpty ? 'Check in at a plan and it lands here.' : _subtitle(p!), style: DsText.caption),
        const SizedBox(height: 14),
        if (p == null)
          const SizedBox(height: 230, child: DsSkeleton(height: 230, radius: DsRadius.lg))
        else if (stamps.isEmpty)
          const _MemoryEmpty()
        else
          SizedBox(
            height: 230,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: stamps.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _MemoryCard(stamp: stamps[i]),
            ),
          ),
      ],
    );
  }

  static String _subtitle(PlanPassport p) {
    final places = p.areas.length;
    final parts = [
      '$places ${places == 1 ? 'area' : 'areas'} of Hyderabad',
      if (p.peopleMet > 0) '${p.peopleMet} ${p.peopleMet == 1 ? 'person' : 'people'} met',
    ];
    return parts.join(' · ');
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.stamp});

  final PassportStamp stamp;

  static const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

  @override
  Widget build(BuildContext context) {
    final c = DsCategory.parse(stamp.category);
    final d = stamp.startsAt.toLocal();
    return Semantics(
      label: '${stamp.title}, ${d.day} ${_months[d.month - 1]}${stamp.area == null ? '' : ', ${stamp.area}'}',
      excludeSemantics: true,
      child: Container(
        width: 172,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(DsRadius.lg), boxShadow: DsShadow.card),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DsPhoto(stamp.coverImageUrl ?? c.fallbackPhoto, category: c),
            const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photo)),
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                width: 46,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  children: [
                    Text(_months[d.month - 1], style: DsText.micro.copyWith(fontSize: 10, color: c.color, letterSpacing: 0.8)),
                    Text('${d.day}', style: DsText.figure.copyWith(fontSize: 20, color: const Color(0xFF18181B))),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 10,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: c.color, shape: BoxShape.circle),
                child: Icon(c.icon, size: 14, color: Colors.white),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stamp.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DsText.label.c(Colors.white).copyWith(height: 1.2),
                  ),
                  if (stamp.area != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(LucideIcons.mapPin, size: 12, color: Color(0xD9FFFFFF)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            stamp.area!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DsText.micro.copyWith(color: const Color(0xD9FFFFFF), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemoryEmpty extends StatelessWidget {
  const _MemoryEmpty();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(DsRadius.lg),
      border: Border.all(color: DsColors.borderStrong),
    ),
    child: Row(
      children: [
        Container(
          width: 64,
          height: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: DsColors.borderStrong, width: 1.5),
            color: DsColors.cream,
          ),
          child: Icon(LucideIcons.imagePlus, size: 22, color: DsColors.faint),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your first plan shows up here', style: DsText.label),
              const SizedBox(height: 4),
              Text('With its photo, the date and where it was. Book a plan from Explore to start.', style: DsText.caption),
            ],
          ),
        ),
      ],
    ),
  );
}
