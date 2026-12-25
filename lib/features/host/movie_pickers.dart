import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/explore_format.dart';

/// A film in cinemas now.
class Film {
  const Film({required this.title, this.poster, this.language});

  final String title;
  final String? poster;
  final String? language;

  factory Film.fromJson(Map<String, dynamic> j) =>
      Film(title: j['title'] as String? ?? '', poster: j['poster'] as String?, language: j['language'] as String?);
}

/// A Hyderabad cinema, nearest first.
class Cinema {
  const Cinema({required this.name, required this.place, required this.area, this.distanceKm, this.lat, this.lng});

  final String name;
  final String place;
  final String area;
  final double? distanceKm;

  /// Where it is, so a post can show distance and directions without a pin.
  final double? lat;
  final double? lng;

  factory Cinema.fromJson(Map<String, dynamic> j) => Cinema(
    name: j['name'] as String? ?? '',
    place: j['place'] as String? ?? '',
    area: j['area'] as String? ?? '',
    distanceKm: (j['distanceKm'] as num?)?.toDouble(),
    lat: (j['lat'] as num?)?.toDouble(),
    lng: (j['lng'] as num?)?.toDouble(),
  );
}

abstract final class MoviesRepository {
  static List<Film>? _films;

  static Future<List<Film>> nowShowing() async {
    if (_films != null) return _films!;
    final res = await apiClient.get('/movies/now-showing');
    final list = (res['films'] as List? ?? const []).whereType<Map<String, dynamic>>().map(Film.fromJson).where((f) => f.title.isNotEmpty);
    return _films = list.toList(growable: false);
  }

  static Future<List<Cinema>> cinemas() async {
    final pos = await UserPosition.lastKnown();
    final res = await apiClient.get('/movies/cinemas', query: pos == null ? null : {'lat': '${pos.latitude}', 'lng': '${pos.longitude}'});
    return (res['cinemas'] as List? ?? const []).whereType<Map<String, dynamic>>().map(Cinema.fromJson).toList(growable: false);
  }
}

/// Posters of what's in cinemas now; tapping one names the plan after it.
/// Hidden when the list isn't available, so the host just types the film.
class NowShowingStrip extends StatefulWidget {
  const NowShowingStrip({super.key, required this.selected, required this.onPick});

  final String selected;
  final ValueChanged<Film> onPick;

  @override
  State<NowShowingStrip> createState() => _NowShowingStripState();
}

class _NowShowingStripState extends State<NowShowingStrip> {
  late final Future<List<Film>> _films = MoviesRepository.nowShowing().catchError((_) => const <Film>[]);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Film>>(
      future: _films,
      builder: (context, snap) {
        final films = snap.data ?? const <Film>[];
        if (films.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('NOW SHOWING', style: DsText.eyebrow.c(DsColors.muted)),
            const SizedBox(height: 10),
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: films.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final f = films[i];
                  final on = widget.selected.toLowerCase().startsWith(f.title.toLowerCase());
                  return NytoPressable(
                    scale: 0.95,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onPick(f);
                    },
                    child: SizedBox(
                      width: 92,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            height: 128,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(DsRadius.sm),
                              border: Border.all(color: on ? DsColors.terracotta : Colors.transparent, width: 3),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(DsRadius.sm - 3),
                              child: f.poster == null ? DsPhoto(null, category: DsCategory.movies) : DsPhoto(f.poster),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(f.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.micro.c(DsColors.ink)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }
}

/// Cinemas nearest first. Picking one sets the venue and neighbourhood;
/// "Another cinema" lets the host type their own.
class CinemaPicker extends StatefulWidget {
  const CinemaPicker({super.key, required this.selected, required this.onPick, required this.onOther, required this.other});

  final String? selected;
  final ValueChanged<Cinema> onPick;
  final VoidCallback onOther;

  /// True while the host is typing their own cinema.
  final bool other;

  @override
  State<CinemaPicker> createState() => _CinemaPickerState();
}

class _CinemaPickerState extends State<CinemaPicker> {
  late Future<List<Cinema>> _cinemas = MoviesRepository.cinemas();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Cinema>>(
      future: _cinemas,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Column(
            children: [
              for (var i = 0; i < 3; i++)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: DsSkeleton(height: 64, radius: DsRadius.md),
                ),
            ],
          );
        }
        if (snap.hasError) {
          return DsCard(
            onTap: () => setState(() => _cinemas = MoviesRepository.cinemas()),
            child: Text('Couldn’t load cinemas. Tap to try again.', style: DsText.caption),
          );
        }
        final cinemas = snap.data ?? const <Cinema>[];
        return Column(
          children: [
            for (final c in cinemas)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _CinemaRow(cinema: c, selected: !widget.other && widget.selected == c.name, onTap: () => widget.onPick(c)),
              ),
            _OtherRow(selected: widget.other, onTap: widget.onOther),
          ],
        );
      },
    );
  }
}

class _CinemaRow extends StatelessWidget {
  const _CinemaRow({required this.cinema, required this.selected, required this.onTap});

  final Cinema cinema;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final km = cinema.distanceKm;
    final near = km != null && km <= UserPosition.nearbyKm;
    return Semantics(
      button: true,
      selected: selected,
      child: NytoPressable(
        scale: 0.98,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: selected ? DsColors.violetSoft : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.md),
            border: Border.all(color: selected ? DsColors.violet : DsColors.border, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: DsColors.violetSoft, borderRadius: BorderRadius.circular(DsRadius.sm)),
                child: const Icon(LucideIcons.clapperboard, size: 18, color: DsColors.violet),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cinema.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                    Text(cinema.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Distance when we know it, else the neighbourhood.
              Text(near ? '${km < 10 ? km.toStringAsFixed(1) : km.round()} km' : cinema.area, style: DsText.labelSm.c(DsColors.muted)),
              const SizedBox(width: 8),
              DsSelectDot(selected: selected, check: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _OtherRow extends StatelessWidget {
  const _OtherRow({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NytoPressable(
      scale: 0.98,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: DsColors.card,
          borderRadius: BorderRadius.circular(DsRadius.md),
          border: Border.all(color: selected ? DsColors.violet : DsColors.border),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.plus, size: 18, color: DsColors.muted),
            const SizedBox(width: 12),
            Expanded(child: Text('Another cinema', style: DsText.label)),
            DsSelectDot(selected: selected, check: true),
          ],
        ),
      ),
    );
  }
}
