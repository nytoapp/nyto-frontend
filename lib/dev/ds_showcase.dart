import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';

/// Developer-only showcase of the District design system.
/// Run with: flutter run -t lib/dev/ds_showcase.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark),
  );
  runApp(MaterialApp(debugShowCheckedModeBanner: false, theme: DsTheme.of(AppTheme.light), home: const DsShowcase()));
}

class DsShowcase extends StatefulWidget {
  const DsShowcase({super.key});

  @override
  State<DsShowcase> createState() => _DsShowcaseState();
}

class _DsShowcaseState extends State<DsShowcase> {
  DsCategory _cat = DsCategory.all;
  int _seg = 0;
  bool _day = false;
  int _opt = 1;

  static const _photo = 'https://images.unsplash.com/photo-1559339352-11d035aa65de?auto=format&fit=crop&w=900&q=80';

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, top + 12, 20, 40),
        children: [
          Row(
            children: [
              DsButton(
                '🇮🇳 Hyderabad',
                style: DsButtonStyle.outline,
                size: DsButtonSize.sm,
                trailingIcon: LucideIcons.chevronDown,
                onTap: () {},
              ),
              const Spacer(),
              DsBadge.soft('Clubs', color: DsColors.violetSoft, fg: DsColors.violet, icon: LucideIcons.sparkles),
              const SizedBox(width: 8),
              DsIconButton(LucideIcons.bell, dot: true, onTap: () => showDsToast(context, 'Reminder set! Badminton Doubles opens in 2d.')),
            ],
          ),
          const SizedBox(height: 18),
          const DsSectionHeader(hero: true, eyebrow: 'Curated experiences • Hyderabad', title: 'What’s alive near you'),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: DsCategory.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final c = DsCategory.values[i];
                return DsCategoryPill(category: c, active: c == _cat, onTap: () => setState(() => _cat = c));
              },
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              DsFilterPill(label: _day ? 'Today' : 'Day', active: _day, onTap: () => setState(() => _day = !_day)),
              DsFilterPill(label: 'Price', active: false, onTap: _sheet),
              DsFilterPill(label: 'Group type', active: false, onTap: _sheet),
              DsFilterPill(label: 'Host type', active: false, onTap: _sheet),
            ],
          ),
          const SizedBox(height: 26),
          const DsSectionHeader(eyebrow: 'Go out today • Instant', eyebrowIcon: LucideIcons.zap, title: 'Seats you can book right now'),
          const SizedBox(height: 12),
          DsCard(
            padding: EdgeInsets.zero,
            clip: true,
            shadow: DsShadow.card,
            onTap: () {},
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 150,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const DsPhoto(_photo, category: DsCategory.dining),
                      const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photo)),
                      const Positioned(top: 12, left: 12, child: DsBadge('Dining', color: DsColors.terracotta)),
                      const Positioned(top: 12, right: 12, child: DsGlassPill('~19 min', icon: LucideIcons.navigation)),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 12,
                        child: Row(
                          children: [
                            Text('Thu, 10 Dec · 8:00 PM', style: DsText.micro.c(DsColors.dateGold)),
                            const Spacer(),
                            const DsGlassPill('2 spots left'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Jubilee Candlelit Supper Club', style: DsText.headline),
                      const SizedBox(height: 2),
                      Text('Jubilee Hills, Hyderabad', style: DsText.caption),
                      const SizedBox(height: 12),
                      const DsInfoStrip(category: DsCategory.dining, left: '✓ Crowd confirmed (4/4 min)', right: 'All-inclusive'),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: Color(0xB3FAF7F2),
                    border: Border(top: BorderSide(color: DsColors.border)),
                  ),
                  child: Row(
                    children: [
                      const DsAvatarStack(initials: ['R', 'A'], extra: 4),
                      const SizedBox(width: 8),
                      Text('2 spots left', style: DsText.labelSm),
                      const Spacer(),
                      DsButton('₹1,199 / seat', size: DsButtonSize.sm, trailingIcon: LucideIcons.arrowRight, onTap: () {}),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          DsSegmented(
            items: const ['Groups', 'Private', 'Requests'],
            index: _seg,
            badges: const {1: 1, 2: 1},
            onChanged: (i) => setState(() => _seg = i),
          ),
          const SizedBox(height: 18),
          for (final (i, t) in ['Solo', 'Duo / Pair', 'Custom group / Squad'].indexed) ...[
            DsCard(
              onTap: () => setState(() => _opt = i),
              color: _opt == i ? DsColors.terracottaSoft : DsColors.card,
              borderColor: _opt == i ? DsColors.terracotta : DsColors.border,
              child: Row(
                children: [
                  DsSelectDot(selected: _opt == i),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t, style: DsText.bodyStrong),
                        Text('1 spot · Matched by vibe & age group', style: DsText.caption),
                      ],
                    ),
                  ),
                  Text('₹1,199', style: DsText.price),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 16),
          DsButton('Reserve', style: DsButtonStyle.brand, expand: true, onTap: () {}),
          const SizedBox(height: 10),
          DsButton('Continue', expand: true, onTap: () {}),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DsButton('Keep spot', style: DsButtonStyle.soft, size: DsButtonSize.md, onTap: () {}),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DsButton('Follow club', style: DsButtonStyle.club, size: DsButtonSize.md, icon: LucideIcons.plus, onTap: () {}),
              ),
            ],
          ),
          const SizedBox(height: 26),
          const Row(
            children: [
              Expanded(child: DsSkeleton(height: 120, radius: DsRadius.lg)),
              SizedBox(width: 10),
              Expanded(child: DsSkeleton(height: 120, radius: DsRadius.lg)),
            ],
          ),
          const SizedBox(height: 26),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final c in DsCategory.values.skip(1)) DsBadge(c.label, color: c.color)]),
          const SizedBox(height: 16),
          Text('“Warm, effortless conversation over wood-fired plates — a room that starts with her.”', style: DsText.quote),
        ],
      ),
      floatingActionButton: _HostFab(onTap: _sheet),
    );
  }

  void _sheet() {
    showDsSheet(
      context,
      title: 'Day',
      builder: (ctx) {
        return Column(
          children: [
            for (final o in ['All days', 'Today', 'Next 2–3 days', 'This weekend']) ...[
              DsCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                radius: DsRadius.md,
                onTap: () => Navigator.pop(ctx),
                color: o == 'Today' ? DsColors.terracottaSoft : DsColors.card,
                borderColor: o == 'Today' ? DsColors.terracotta : DsColors.border,
                child: Row(
                  children: [
                    Expanded(child: Text(o, style: DsText.label.c(o == 'Today' ? DsColors.terracotta : DsColors.ink))),
                    if (o == 'Today') const Icon(LucideIcons.check, size: 18, color: DsColors.terracotta),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}

class _HostFab extends StatelessWidget {
  const _HostFab({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          gradient: DsGradients.brandWide,
          borderRadius: BorderRadius.circular(DsRadius.pill),
          boxShadow: DsShadow.glow(DsColors.terracotta),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.plus, size: 18, color: Colors.white),
            const SizedBox(width: 8),
            Text('Host a plan', style: DsText.button.c(Colors.white)),
          ],
        ),
      ),
    );
  }
}
