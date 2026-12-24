import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:nyto_app/features/spares/data/spare_repository.dart';
import 'package:nyto_app/features/spares/spare_screen.dart';

/// Post a spare: a movie ticket, a spot in a game, seats at a table. Each kind
/// asks only what it needs.
class PostSpareScreen extends StatefulWidget {
  const PostSpareScreen({super.key});

  /// Returns true when a spare was posted.
  static Future<bool?> open(BuildContext context) =>
      Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PostSpareScreen()));

  @override
  State<PostSpareScreen> createState() => _PostSpareScreenState();
}

enum _Pricing { free, fixed, split }

class _PostSpareScreenState extends State<PostSpareScreen> {
  SpareKind _kind = SpareKind.movie;
  final _title = TextEditingController();
  final _venue = TextEditingController();
  final _area = TextEditingController();
  final _seats = TextEditingController();
  final _face = TextEditingController();
  final _price = TextEditingController();
  final _note = TextEditingController();
  DateTime? _when;
  int _spots = 1;
  _Pricing _pricing = _Pricing.fixed;
  ({double lat, double lng})? _point;
  String? _pointSource;
  bool _locating = false;
  Uint8List? _ticket;
  String _ticketMime = 'image/jpeg';
  bool _posting = false;

  static const _minLead = Duration(minutes: 30);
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
    if (_pricing == _Pricing.fixed) {
      final p = _priceValue;
      if (p == null) return 'Add the price per $_unitWord';
      if (_kind == SpareKind.movie && _faceValue != null && p > _faceValue!) return 'Ask ₹$_faceValue or less';
    }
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
    _Pricing.fixed => _priceValue,
  };

  Future<void> _useHere() async {
    _dropFocus();
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) showDsToast(context, 'Location is off. Paste a Google Maps link instead.', icon: LucideIcons.mapPinOff);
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
      if (mounted) showDsToast(context, 'Couldn’t get your location. Try a Maps link.', icon: LucideIcons.mapPinOff);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pasteLink() async {
    _dropFocus();
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    final looksLikeMaps =
        clip.contains('maps.app.goo.gl') || clip.contains('google.') && clip.contains('maps') || clip.contains('goo.gl/maps');
    final link = await showDsSheet<String>(
      context,
      title: 'Paste a Google Maps link',
      subtitle: 'In Google Maps, open the place, tap Share, then Copy link.',
      builder: (ctx) => _LinkSheet(initial: looksLikeMaps ? clip : ''),
    );
    if (link == null || link.isEmpty || !mounted) return;
    setState(() => _locating = true);
    try {
      final p = await spareRepository.resolveLink(link);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _point = p;
        _pointSource = 'From your Maps link';
      });
    } catch (e) {
      if (mounted) showDsToast(context, e.toString(), icon: LucideIcons.circleAlert);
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
      initialTime: _when == null ? TimeOfDay.fromDateTime(earliest.add(const Duration(minutes: 30))) : TimeOfDay.fromDateTime(_when!),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (picked.isBefore(earliest)) {
      showDsToast(context, 'Pick a time at least 30 minutes from now.', icon: LucideIcons.clock);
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

  @override
  Widget build(BuildContext context) {
    final missing = _missing;
    return Scaffold(
      backgroundColor: DsColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            DsTopBar(title: 'Post a spare', subtitle: 'Free on NYTO', onBack: () => Navigator.of(context).pop()),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 32),
                children: [
                  _Label('What’s spare?'),
                  Row(
                    children: [
                      for (final k in SpareKind.values) ...[
                        if (k != SpareKind.values.first) const SizedBox(width: 10),
                        Expanded(
                          child: _KindTile(kind: k, selected: k == _kind, onTap: () => _pickKind(k)),
                        ),
                      ],
                    ],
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
                  const SizedBox(height: 12),
                  _LocationCard(
                    point: _point,
                    source: _pointSource,
                    busy: _locating,
                    onHere: _useHere,
                    onLink: _pasteLink,
                    onClear: () => setState(() => _point = null),
                  ),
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
                  const SizedBox(height: 24),
                  _Label('Price'),
                  _PricingPicker(kind: _kind, value: _pricing, onChanged: (p) => setState(() => _pricing = p)),
                  if (_pricing == _Pricing.fixed) ...[
                    const SizedBox(height: 12),
                    _Field(
                      controller: _price,
                      label: 'Price per $_unitWord',
                      hint: _kind == SpareKind.movie && _faceValue != null ? 'Up to ₹$_faceValue' : 'e.g. 150',
                      max: 5,
                      money: true,
                    ),
                    if (_kind == SpareKind.movie)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, left: 4),
                        child: Row(
                          children: [
                            Icon(LucideIcons.shieldCheck, size: 14, color: DsColors.emeraldDeep),
                            const SizedBox(width: 6),
                            Expanded(child: Text('Never more than the printed price. No resale for profit.', style: DsText.caption)),
                          ],
                        ),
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
                          'Posting is free. Whoever claims pays you directly. It comes down by itself once it starts.',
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
                'Post it',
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

class _KindTile extends StatelessWidget {
  const _KindTile({required this.kind, required this.selected, required this.onTap});

  final SpareKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = kind.category;
    return Semantics(
      selected: selected,
      button: true,
      label: kind.label,
      child: NytoPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: 108,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? c.soft : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.md),
            border: Border.all(color: selected ? c.color : DsColors.border, width: selected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: selected ? c.color : c.soft, shape: BoxShape.circle),
                child: Icon(kind.icon, size: 18, color: selected ? Colors.white : c.color),
              ),
              const Spacer(),
              Text(kind.label, maxLines: 2, style: DsText.labelSm.c(selected ? c.text : DsColors.ink)),
            ],
          ),
        ),
      ),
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
  const _LocationCard({
    required this.point,
    required this.source,
    required this.busy,
    required this.onHere,
    required this.onLink,
    required this.onClear,
  });

  final ({double lat, double lng})? point;
  final String? source;
  final bool busy;
  final VoidCallback onHere;
  final VoidCallback onLink;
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
            Row(
              children: [
                Expanded(
                  child: DsButton(
                    'I’m there now',
                    style: DsButtonStyle.soft,
                    size: DsButtonSize.sm,
                    icon: LucideIcons.locateFixed,
                    onTap: busy ? null : onHere,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DsButton(
                    'Maps link',
                    style: DsButtonStyle.soft,
                    size: DsButtonSize.sm,
                    icon: LucideIcons.link,
                    onTap: busy ? null : onLink,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.initial});

  final String initial;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Field(controller: _c, label: 'Google Maps link', hint: 'https://maps.app.goo.gl/…', max: 2000, caps: TextCapitalization.none),
          const SizedBox(height: 12),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _c,
            builder: (context, v, _) => DsButton(
              'Use this place',
              style: DsButtonStyle.brand,
              expand: true,
              onTap: v.text.trim().startsWith('http') ? () => Navigator.of(context).pop(v.text.trim()) : null,
            ),
          ),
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
  const _PricingPicker({required this.kind, required this.value, required this.onChanged});

  final SpareKind kind;
  final _Pricing value;
  final ValueChanged<_Pricing> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = <(_Pricing, String, IconData)>[
      (_Pricing.free, 'Free', LucideIcons.gift),
      (_Pricing.fixed, kind == SpareKind.movie ? 'Set a price' : 'Share the cost', LucideIcons.indianRupee),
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
