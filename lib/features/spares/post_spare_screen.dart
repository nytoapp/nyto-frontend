import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/host/movie_pickers.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:nyto_app/features/spares/data/spare_repository.dart';
import 'package:nyto_app/features/spares/spare_screen.dart';

/// Post a spare: a movie ticket or a spot in a game. Each kind
/// asks only what it needs.
class PostSpareScreen extends StatefulWidget {
  const PostSpareScreen({super.key, this.kind = SpareKind.movie});

  /// What's being passed on, chosen in the Host menu.
  final SpareKind kind;

  /// Returns true when a spare was posted.
  static Future<bool?> open(BuildContext context, {SpareKind kind = SpareKind.movie}) =>
      Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => PostSpareScreen(kind: kind)));

  @override
  State<PostSpareScreen> createState() => _PostSpareScreenState();
}

enum _Pricing { free, fixed, split }

class _PostSpareScreenState extends State<PostSpareScreen> {
  late SpareKind _kind = widget.kind;
  final _title = TextEditingController();
  final _venue = TextEditingController();
  final _area = TextEditingController();
  final _seats = TextEditingController();
  final _face = TextEditingController();
  final _price = TextEditingController();
  final _note = TextEditingController();
  DateTime? _when;
  int _spots = 1;
  late _Pricing _pricing = widget.kind == SpareKind.movie ? _Pricing.fixed : _Pricing.free;
  ({double lat, double lng})? _point;
  String? _pointSource;

  /// Movie: the poster's cinema isn't on our list, so they type it.
  bool _ownCinema = false;
  bool _locating = false;
  Uint8List? _ticket;
  String _ticketMime = 'image/jpeg';
  bool _posting = false;

  /// Spares are often last-minute: anything that hasn't started yet.
  static const _minLead = Duration(minutes: 1);

  /// What can be posted. Seats at a table are hosted as a Dining plan.
  static const _kinds = [SpareKind.movie, SpareKind.sports];
  static const _maxLead = Duration(days: 30);

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _venue, _seats, _face, _price]) {
      c.addListener(_onChange);
    }
  }

  void _onChange() => setState(() {});

  /// Pickers and sheets must not hand focus back to a text field when they
  /// close, or the keyboard pops up over the form.
  void _dropFocus() => FocusManager.instance.primaryFocus?.unfocus(disposition: UnfocusDisposition.scope);

  @override
  void dispose() {
    for (final c in [_title, _venue, _area, _seats, _face, _price, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pickKind(SpareKind k) {
    if (k == _kind) return;
    HapticFeedback.selectionClick();
    setState(() {
      _kind = k;
      _spots = _spots.clamp(1, _maxSpots);
      _pricing = switch (k) {
        SpareKind.movie => _Pricing.fixed,
        SpareKind.sports => _Pricing.free,
        SpareKind.dining => _Pricing.split,
      };
      // A movie ticket is free or its printed price: there is no price to type.
      if (k == SpareKind.movie) _price.clear();
    });
  }

  int get _maxSpots => _kind == SpareKind.movie ? 10 : 20;

  int? get _faceValue => int.tryParse(_face.text.trim());
  int? get _priceValue => int.tryParse(_price.text.trim());

  /// The first thing still missing, said plainly; null when ready to post.
  String? get _missing {
    if (_title.text.trim().length < 2) return _kind == SpareKind.movie ? 'Add the movie' : 'Add what it is';
    if (_venue.text.trim().length < 2) return 'Add the ${_venueWord.toLowerCase()}';
    if (_when == null) return 'Pick the date and time';
    if (_kind == SpareKind.movie) {
      if (_seats.text.trim().isEmpty) return 'Add the seat numbers';
      if (_faceValue == null) return 'Add the printed ticket price';
    }
    if (_pricing == _Pricing.fixed && _kind != SpareKind.movie && _priceValue == null) return 'Add the cost per $_unitWord';
    return null;
  }

  String get _venueWord => switch (_kind) {
    SpareKind.movie => 'Theatre',
    SpareKind.sports => 'Ground or court',
    SpareKind.dining => 'Restaurant or café',
  };

  String get _unitWord => switch (_kind) {
    SpareKind.movie => 'ticket',
    SpareKind.sports => 'spot',
    SpareKind.dining => 'seat',
  };

  int? get _pricePerSpot => switch (_pricing) {
    _Pricing.free => 0,
    _Pricing.split => null,
    // Movies: exactly the printed price. Games: the share of the court.
    _Pricing.fixed => _kind == SpareKind.movie ? _faceValue : _priceValue,
  };

  Future<void> _useHere() async {
    _dropFocus();
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) showDsToast(context, 'Location is off. Turn it on to pin the place.', icon: LucideIcons.mapPinOff);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)),
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _point = (lat: pos.latitude, lng: pos.longitude);
        _pointSource = 'Where you are now';
      });
    } catch (_) {
      if (mounted) showDsToast(context, 'Couldn’t get your location. Try again outside.', icon: LucideIcons.mapPinOff);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickTicket() async {
    _dropFocus();
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 2400, imageQuality: 78);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 1100000) {
        if (mounted) showDsToast(context, 'That image is too large. Try a screenshot of the ticket.', icon: LucideIcons.image);
        return;
      }
      final name = file.name.toLowerCase();
      setState(() {
        _ticket = bytes;
        _ticketMime = name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
      });
    } catch (_) {
      if (mounted) showDsToast(context, 'Couldn’t open your photos.', icon: LucideIcons.image);
    }
  }

  Future<void> _pickWhen() async {
    _dropFocus();
    final now = DateTime.now();
    final earliest = now.add(_minLead);
    final day = await showDatePicker(
      context: context,
      builder: _themed,
      initialDate: _when ?? earliest,
      firstDate: DateTime(earliest.year, earliest.month, earliest.day),
      lastDate: now.add(_maxLead),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      builder: _themed,
      initialTime: _when == null ? TimeOfDay.fromDateTime(earliest.add(const Duration(minutes: 60))) : TimeOfDay.fromDateTime(_when!),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (picked.isBefore(earliest)) {
      showDsToast(context, 'That time has passed. Pick a later one.', icon: LucideIcons.clock);
      return;
    }
    setState(() => _when = picked);
  }

  static Widget _themed(BuildContext context, Widget? child) {
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        colorScheme: base.colorScheme.copyWith(
          primary: DsColors.terracotta,
          onPrimary: Colors.white,
          surface: DsColors.canvas,
          onSurface: DsColors.ink,
          primaryContainer: DsColors.terracottaSoft,
          onPrimaryContainer: DsColors.ink,
          secondaryContainer: DsColors.terracottaSoft,
          onSecondaryContainer: DsColors.ink,
          tertiaryContainer: DsColors.cream,
          onTertiaryContainer: DsColors.ink,
          surfaceContainerHighest: DsColors.cream,
          outline: DsColors.border,
        ),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: DsColors.terracotta)),
      ),
      child: child!,
    );
  }

  Future<void> _post() async {
    if (_missing != null || _posting) return;
    FocusScope.of(context).unfocus();
    setState(() => _posting = true);
    try {
      final spare = await spareRepository.create(
        SpareDraft(
          kind: _kind,
          title: _title.text.trim(),
          venueName: _venue.text.trim(),
          area: _area.text.trim(),
          startsAt: _when!,
          spots: _spots,
          lat: _point?.lat,
          lng: _point?.lng,
          pricePerSpot: _pricePerSpot,
          faceValue: _kind == SpareKind.movie ? _faceValue : null,
          seats: _kind == SpareKind.movie ? _seats.text.trim() : null,
          note: _note.text.trim(),
          ticketBase64: _kind == SpareKind.movie && _ticket != null ? base64Encode(_ticket!) : null,
          ticketMime: _kind == SpareKind.movie && _ticket != null ? _ticketMime : null,
        ),
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showDsToast(context, 'Posted. People nearby can claim it now.', icon: LucideIcons.partyPopper);
      final nav = Navigator.of(context);
      nav.pop(true);
      await SpareScreen.open(nav.context, spare);
    } catch (e) {
      if (mounted) showDsToast(context, e.toString(), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  /// Picks one of Hyderabad's cinemas: name, area and map point in one tap.
  Future<void> _pickCinema() async {
    FocusScope.of(context).unfocus();
    await showDsSheet<void>(
      context,
      title: 'Which cinema?',
      subtitle: 'Nearest first. Picking one also pins it on the map.',
      builder: (ctx) => CinemaPicker(
        selected: _venue.text.trim(),
        other: false,
        onPick: (c) {
          setState(() {
            _venue.text = c.name;
            _area.text = c.area;
            if (c.lat != null && c.lng != null) {
              _point = (lat: c.lat!, lng: c.lng!);
              _pointSource = c.name;
            }
          });
          Navigator.pop(ctx);
        },
        onOther: () {
          setState(() {
            _ownCinema = true;
            _venue.clear();
          });
          Navigator.pop(ctx);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final missing = _missing;
    return Scaffold(
      backgroundColor: DsColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            DsTopBar(
              title: _kind == SpareKind.movie ? 'Pass on a ticket' : 'Fill a spot',
              subtitle: 'Free to post on NYTO',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 32),
                children: [
                  _KindSwitch(kinds: _kinds, value: _kind, onChanged: _pickKind),
                  const SizedBox(height: 14),
                  _SparePreview(
                    kind: _kind,
                    title: _title.text.trim(),
                    venue: _venue.text.trim(),
                    area: _area.text.trim(),
                    when: _when,
                    spots: _spots,
                    price: _pricePerSpot,
                    split: _pricing == _Pricing.split,
                  ),
                  const SizedBox(height: 24),
                  _Label(switch (_kind) {
                    SpareKind.movie => 'The show',
                    SpareKind.sports => 'The game',
                    SpareKind.dining => 'The table',
                  }),
                  _Field(
                    controller: _title,
                    label: switch (_kind) {
                      SpareKind.movie => 'Movie',
                      SpareKind.sports => 'What are you playing?',
                      SpareKind.dining => 'What’s the plan?',
                    },
                    hint: switch (_kind) {
                      SpareKind.movie => 'e.g. Pushpa 3, Telugu, IMAX',
                      SpareKind.sports => 'e.g. Box cricket, need 2 more',
                      SpareKind.dining => 'e.g. Biryani lunch, 2 seats free',
                    },
                    max: 80,
                  ),
                  const SizedBox(height: 12),
                  if (_kind == SpareKind.movie && !_ownCinema) ...[
                    _CinemaField(name: _venue.text.trim(), area: _area.text.trim(), onTap: _pickCinema),
                  ] else ...[
                    _Field(
                      controller: _venue,
                      label: _venueWord,
                      hint: switch (_kind) {
                        SpareKind.movie => 'e.g. PVR Inorbit, Screen 4',
                        SpareKind.sports => 'e.g. Gachibowli Box Arena',
                        SpareKind.dining => 'e.g. Paradise, Secunderabad',
                      },
                      max: 100,
                    ),
                    const SizedBox(height: 12),
                    _Field(controller: _area, label: 'Area (optional)', hint: 'e.g. Madhapur', max: 60),
                  ],
                  // A cinema from the list already carries its pin.
                  if (_kind != SpareKind.movie || _ownCinema) ...[
                    const SizedBox(height: 12),
                    _LocationCard(
                      point: _point,
                      source: _pointSource,
                      busy: _locating,
                      onHere: _useHere,
                      onClear: () => setState(() => _point = null),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _Label('When'),
                  DsCard(
                    onTap: _pickWhen,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        _IconBox(icon: LucideIcons.calendarDays),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_when == null ? 'Pick a date and time' : ExploreFormat.when(_when!), style: DsText.label),
                              Text(_kind == SpareKind.movie ? 'Show time' : 'Start time', style: DsText.caption),
                            ],
                          ),
                        ),
                        Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _Label('How many'),
                  DsCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(child: Text(_kind.units(_spots), style: DsText.title4)),
                        DsIconButton(LucideIcons.minus, onTap: _spots > 1 ? () => setState(() => _spots--) : null),
                        const SizedBox(width: 10),
                        DsIconButton(LucideIcons.plus, onTap: _spots < _maxSpots ? () => setState(() => _spots++) : null),
                      ],
                    ),
                  ),
                  if (_kind == SpareKind.movie) ...[
                    const SizedBox(height: 24),
                    _Label('Ticket'),
                    _Field(controller: _seats, label: 'Seat numbers', hint: 'e.g. H12, H13', max: 60, caps: TextCapitalization.characters),
                    const SizedBox(height: 12),
                    _Field(controller: _face, label: 'Printed price per ticket', hint: 'e.g. 250', max: 5, money: true),
                    const SizedBox(height: 12),
                    _TicketPicker(bytes: _ticket, onPick: _pickTicket, onRemove: () => setState(() => _ticket = null)),
                  ],
                  SizedBox(height: _kind == SpareKind.movie ? 12 : 24),
                  if (_kind != SpareKind.movie) _Label('Price'),
                  _PricingPicker(kind: _kind, face: _faceValue, value: _pricing, onChanged: (p) => setState(() => _pricing = p)),
                  if (_kind == SpareKind.movie)
                    Padding(
                      padding: const EdgeInsets.only(top: 10, left: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(LucideIcons.shieldCheck, size: 14, color: DsColors.emeraldDeep),
                          const SizedBox(width: 6),
                          Expanded(child: Text('NYTO never allows selling above the printed price.', style: DsText.caption)),
                        ],
                      ),
                    ),
                  if (_pricing == _Pricing.fixed && _kind != SpareKind.movie) ...[
                    const SizedBox(height: 12),
                    _Field(
                      controller: _price,
                      label: 'Your share of the cost, per $_unitWord',
                      hint: 'e.g. 150 for the court',
                      max: 5,
                      money: true,
                    ),
                  ],
                  const SizedBox(height: 24),
                  _Label('Anything else? (optional)'),
                  _Field(controller: _note, label: 'Note', hint: 'e.g. Meet at the entrance 10 min before', max: 280, lines: 3),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(LucideIcons.heartHandshake, size: 16, color: DsColors.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Whoever takes it pays you directly. Your post comes down by itself once it starts.',
                          style: DsText.caption,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            DsActionBar(
              leading: missing == null ? null : Text(missing, maxLines: 2, style: DsText.caption.c(DsColors.muted)),
              action: DsButton(
                _kind == SpareKind.movie ? 'Post ticket' : 'Post spot',
                style: DsButtonStyle.brand,
                icon: LucideIcons.send,
                loading: _posting,
                onTap: missing == null ? _post : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10, left: 2),
    child: Text(text, style: DsText.title4),
  );
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon, this.tone});

  final IconData icon;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final c = tone ?? DsColors.terracotta;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(DsRadius.sm)),
      child: Icon(icon, color: c, size: 20),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.max,
    this.lines = 1,
    this.money = false,
    this.caps = TextCapitalization.sentences,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final int max;
  final int lines;
  final bool money;
  final TextCapitalization caps;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(DsRadius.md),
      borderSide: BorderSide(color: c, width: w),
    );
    return TextField(
      controller: controller,
      maxLength: money ? null : max,
      minLines: lines,
      maxLines: lines,
      keyboardType: money ? TextInputType.number : null,
      inputFormatters: money ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(max)] : null,
      textCapitalization: money ? TextCapitalization.none : caps,
      style: DsText.body.c(DsColors.ink),
      cursorColor: DsColors.terracotta,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: money ? '₹ ' : null,
        prefixStyle: DsText.body.c(DsColors.ink),
        filled: true,
        fillColor: DsColors.card,
        counterText: '',
        labelStyle: DsText.callout.c(DsColors.muted),
        floatingLabelStyle: DsText.labelSm.c(DsColors.terracotta),
        hintStyle: DsText.callout.c(DsColors.faint),
        alignLabelWithHint: lines > 1,
        enabledBorder: border(DsColors.border),
        focusedBorder: border(DsColors.terracotta, 1.5),
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.point, required this.source, required this.busy, required this.onHere, required this.onClear});

  final ({double lat, double lng})? point;
  final String? source;
  final bool busy;
  final VoidCallback onHere;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final set = point != null;
    return DsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _IconBox(icon: set ? LucideIcons.mapPinCheck : LucideIcons.mapPin, tone: set ? DsColors.emeraldDeep : null),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(set ? 'On the map' : 'Pin it on the map', style: DsText.label),
                    Text(
                      set ? '$source · people see how far it is' : 'So people see how far it is and get directions',
                      style: DsText.caption,
                    ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: DsColors.terracotta))
              else if (set)
                DsIconButton(LucideIcons.x, filled: false, size: 34, tooltip: 'Remove the map point', onTap: onClear),
            ],
          ),
          if (!set) ...[
            const SizedBox(height: 14),
            DsButton(
              'Use where I am now',
              style: DsButtonStyle.soft,
              size: DsButtonSize.sm,
              icon: LucideIcons.locateFixed,
              expand: true,
              onTap: busy ? null : onHere,
            ),
          ],
        ],
      ),
    );
  }
}

class _TicketPicker extends StatelessWidget {
  const _TicketPicker({required this.bytes, required this.onPick, required this.onRemove});

  final Uint8List? bytes;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final b = bytes;
    return DsCard(
      onTap: b == null ? onPick : null,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          if (b == null)
            const _IconBox(icon: LucideIcons.imageUp, tone: DsColors.violet)
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(DsRadius.xs),
              child: Image.memory(b, width: 44, height: 56, fit: BoxFit.cover),
            ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b == null ? 'Add the ticket (optional)' : 'Ticket added', style: DsText.label),
                Text(
                  b == null ? 'A screenshot works. It stays locked until an hour before the show.' : 'Locked until an hour before the show',
                  style: DsText.caption,
                ),
              ],
            ),
          ),
          if (b != null) DsIconButton(LucideIcons.trash2, filled: false, size: 34, tooltip: 'Remove the ticket', onTap: onRemove),
        ],
      ),
    );
  }
}

class _PricingPicker extends StatelessWidget {
  const _PricingPicker({required this.kind, required this.face, required this.value, required this.onChanged});

  final SpareKind kind;

  /// The printed ticket price, once typed.
  final int? face;
  final _Pricing value;
  final ValueChanged<_Pricing> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = <(_Pricing, String, IconData)>[
      (_Pricing.free, 'Free', LucideIcons.gift),
      (
        _Pricing.fixed,
        kind == SpareKind.movie ? (face == null ? 'Printed price' : 'Printed price · ₹$face') : 'Share the cost',
        LucideIcons.indianRupee,
      ),
      if (kind == SpareKind.dining) (_Pricing.split, 'Split the bill', LucideIcons.receipt),
    ];
    return Row(
      children: [
        for (final (p, label, icon) in options) ...[
          if (p != options.first.$1) const SizedBox(width: 8),
          Expanded(
            child: NytoPressable(
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(p);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p == value ? DsColors.ink : DsColors.card,
                  borderRadius: BorderRadius.circular(DsRadius.pill),
                  border: Border.all(color: p == value ? DsColors.ink : DsColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: p == value ? DsColors.onInk : DsColors.muted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.labelSm.c(p == value ? DsColors.onInk : DsColors.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The cinema a movie spare is at, picked from the list.
class _CinemaField extends StatelessWidget {
  const _CinemaField({required this.name, required this.area, required this.onTap});

  final String name;
  final String area;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final picked = name.isNotEmpty;
    return DsCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: DsColors.violet.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(DsRadius.sm)),
            child: const Icon(LucideIcons.clapperboard, size: 20, color: DsColors.violet),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(picked ? name : 'Pick a cinema', style: DsText.label),
                Text(
                  picked ? (area.isEmpty ? 'Tap to change' : '$area · tap to change') : 'From the Hyderabad list, nearest first',
                  style: DsText.caption,
                ),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

/// Movie ticket or game spot, as one compact segmented switch.
class _KindSwitch extends StatelessWidget {
  const _KindSwitch({required this.kinds, required this.value, required this.onChanged});

  final List<SpareKind> kinds;
  final SpareKind value;
  final ValueChanged<SpareKind> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(DsRadius.pill)),
      child: Row(
        children: [
          for (final k in kinds)
            Expanded(
              child: Semantics(
                selected: k == value,
                button: true,
                label: k.label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(k),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: k == value ? k.category.soft : Colors.transparent,
                      borderRadius: BorderRadius.circular(DsRadius.pill),
                      boxShadow: k == value
                          ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, 2))]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(k.icon, size: 15, color: k == value ? k.category.color : DsColors.muted),
                        const SizedBox(width: 6),
                        Text(k.label, style: DsText.labelSm.c(k == value ? k.category.text : DsColors.muted)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The post as people nearby will see it, filling in as the form does.
class _SparePreview extends StatelessWidget {
  const _SparePreview({
    required this.kind,
    required this.title,
    required this.venue,
    required this.area,
    required this.when,
    required this.spots,
    required this.price,
    required this.split,
  });

  final SpareKind kind;
  final String title;
  final String venue;
  final String area;
  final DateTime? when;
  final int spots;
  final int? price;
  final bool split;

  @override
  Widget build(BuildContext context) {
    final c = kind.category;
    final place = [venue, area].where((x) => x.isNotEmpty).join(' · ');
    final priceText = split ? 'Split' : (price == null ? '₹ —' : (price == 0 ? 'Free' : '₹$price'));
    Widget ghost(double w) => Container(
      width: w,
      height: 10,
      decoration: BoxDecoration(color: DsColors.border, borderRadius: BorderRadius.circular(5)),
    );
    return Semantics(
      label: 'Preview of your post',
      child: Container(
        height: 112,
        decoration: BoxDecoration(
          color: DsColors.card,
          borderRadius: BorderRadius.circular(DsRadius.md),
          border: Border.all(color: DsColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(kind.photo.replaceFirst('asset://', 'assets/'), fit: BoxFit.cover),
                  DecoratedBox(decoration: BoxDecoration(color: c.color.withValues(alpha: 0.35))),
                  Center(child: Icon(kind.icon, color: Colors.white, size: 26)),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${kind.units(spots).toUpperCase()} UP FOR GRABS', style: DsText.micro.c(c.color)),
                    const SizedBox(height: 4),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: title.isEmpty
                          ? Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: ghost(140))
                          : Text(title, key: ValueKey(title), maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                    ),
                    const SizedBox(height: 4),
                    place.isEmpty
                        ? Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: ghost(100))
                        : Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                    const Spacer(),
                    Row(
                      children: [
                        Icon(LucideIcons.clock, size: 13, color: DsColors.muted),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            when == null ? 'Time not set' : ExploreFormat.when(when!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DsText.micro.c(DsColors.muted),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(DsRadius.pill)),
                          child: Text(priceText, style: DsText.labelSm.c(c.text)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
