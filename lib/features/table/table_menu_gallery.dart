import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:video_player/video_player.dart';

/// Muted food reel from NYTO kitchens — story-style progress, tap left/right
/// to step, pause control. These are brand clips, not this venue's dishes,
/// so the reel never labels a clip as a specific course.
///
/// Respects reduced motion: with animations off it loads paused and waits
/// for the guest to press play.
class TableMenuGallery extends StatefulWidget {
  const TableMenuGallery({
    super.key,
    required this.tableId,
    required this.inclusions,
  });

  final String tableId;

  /// Kept for API compatibility with callers; the reel does not use it.
  final List<String> inclusions;

  /// Lighter clips first so the reel starts fast on device.
  static const _allClips = <String>[
    'assets/menu/videos/menu_05.mp4',
    'assets/menu/videos/menu_06.mp4',
    'assets/menu/videos/menu_07.mp4',
    'assets/menu/videos/menu_08.mp4',
    'assets/menu/videos/menu_09.mp4',
    'assets/menu/videos/menu_04.mp4',
  ];

  @override
  State<TableMenuGallery> createState() => _TableMenuGalleryState();
}

class _TableMenuGalleryState extends State<TableMenuGallery>
    with WidgetsBindingObserver {
  late final List<String> _clips;
  int _index = 0;
  VideoPlayerController? _current;
  VideoPlayerController? _next;
  bool _ready = false;
  bool _failed = false;
  bool _paused = false;
  bool _pauseDecided = false;
  double _progress = 0;
  bool _advancing = false;
  bool _prefetching = false;
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clips = _clipsForTable();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_pauseDecided) {
      _pauseDecided = true;
      _paused = MediaQuery.disableAnimationsOf(context);
      unawaited(_loadIndex(0, prefetchNext: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _current?.removeListener(_onTick);
    _current?.dispose();
    _next?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_ensurePlaying(_current));
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _current?.pause();
    }
  }

  List<String> _clipsForTable() {
    final seed = widget.tableId.hashCode.abs();
    final order = List<String>.from(TableMenuGallery._allClips);
    order.sort((a, b) => (a.hashCode ^ seed).compareTo(b.hashCode ^ seed));
    return order;
  }

  Future<VideoPlayerController?> _init(String asset) async {
    final controller = VideoPlayerController.asset(asset);
    try {
      await controller.initialize();
      await controller.setLooping(false);
      await controller.setVolume(0);
      return controller;
    } catch (_) {
      await controller.dispose();
      return null;
    }
  }

  Future<void> _ensurePlaying(VideoPlayerController? controller) async {
    if (_paused) return;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      if (!controller.value.isPlaying) {
        await controller.play();
      }
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted || _paused || !identical(_current, controller)) return;
      if (!controller.value.isPlaying &&
          controller.value.position <
              controller.value.duration - const Duration(milliseconds: 200)) {
        await controller.seekTo(controller.value.position);
        await controller.play();
      }
    } catch (_) {}
  }

  Future<void> _loadIndex(
    int index, {
    required bool prefetchNext,
    int attempts = 0,
  }) async {
    if (_clips.isEmpty) return;
    final gen = ++_loadGen;
    final i = index % _clips.length;

    VideoPlayerController? controller;
    final expectedNext = (_index + 1) % _clips.length;
    if (_next != null && i == expectedNext) {
      controller = _next;
      _next = null;
    } else {
      await _next?.dispose();
      _next = null;
      controller = await _init(_clips[i]);
    }

    if (gen != _loadGen) {
      await controller?.dispose();
      return;
    }

    final old = _current;
    old?.removeListener(_onTick);
    if (!mounted) {
      await controller?.dispose();
      return;
    }

    if (controller == null) {
      // Try the next clip, but never loop forever if every asset fails.
      if (attempts + 1 < _clips.length) {
        await _loadIndex(
          i + 1,
          prefetchNext: prefetchNext,
          attempts: attempts + 1,
        );
      } else if (_current == null) {
        setState(() => _failed = true);
      }
      return;
    }

    setState(() {
      _current = controller;
      _index = i;
      _ready = true;
      _progress = 0;
      _advancing = false;
    });
    controller.addListener(_onTick);
    await controller.seekTo(Duration.zero);
    await _ensurePlaying(controller);
    await old?.dispose();

    if (!prefetchNext || _clips.length <= 1 || gen != _loadGen) return;

    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (!mounted || gen != _loadGen) return;
      unawaited(_prefetchNext(i));
    });
  }

  Future<void> _prefetchNext(int currentIndex) async {
    if (_prefetching || _clips.length <= 1) return;
    _prefetching = true;
    try {
      final nextIndex = (currentIndex + 1) % _clips.length;
      if (_next != null) return;
      final warmed = await _init(_clips[nextIndex]);
      if (!mounted) {
        await warmed?.dispose();
        return;
      }
      await _ensurePlaying(_current);
      await _next?.dispose();
      _next = warmed;
    } finally {
      _prefetching = false;
    }
  }

  void _onTick() {
    final c = _current;
    if (c == null || !c.value.isInitialized || !mounted) return;

    final total = c.value.duration.inMilliseconds;
    if (total <= 0) return;

    final pos = c.value.position.inMilliseconds.clamp(0, total);
    final nextProgress = pos / total;
    if ((nextProgress - _progress).abs() > 0.008) {
      setState(() => _progress = nextProgress);
    }

    final nearEnd =
        c.value.duration > Duration.zero &&
        c.value.position >=
            c.value.duration - const Duration(milliseconds: 120);
    final stalled =
        !c.value.isPlaying && !nearEnd && c.value.position > Duration.zero;

    if (nearEnd && !_advancing) {
      _advancing = true;
      c.removeListener(_onTick);
      unawaited(_goTo(_index + 1));
      return;
    }

    if (stalled && !_paused) {
      unawaited(_ensurePlaying(c));
    }
  }

  Future<void> _goTo(int index) async {
    await _loadIndex(index, prefetchNext: true);
  }

  void _step(bool forward) {
    if (_clips.isEmpty) return;
    final target = forward
        ? _index + 1
        : (_index - 1 < 0 ? _clips.length - 1 : _index - 1);
    unawaited(_goTo(target));
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _current?.pause();
    } else {
      unawaited(_ensurePlaying(_current));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _current;
    final showVideo = _ready && c != null && c.value.isInitialized;

    return ClipRRect(
      borderRadius: BorderRadius.circular(NytoRadius.card),
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: LayoutBuilder(
          builder: (context, box) {
            return Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: NytoGradients.cinematic),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: showVideo
                      ? SizedBox.expand(
                          key: ValueKey(c),
                          child: FittedBox(
                            fit: BoxFit.cover,
                            clipBehavior: Clip.hardEdge,
                            child: SizedBox(
                              width: c.value.size.width,
                              height: c.value.size.height,
                              child: VideoPlayer(c),
                            ),
                          ),
                        )
                      : Center(
                          key: const ValueKey('placeholder'),
                          child: _failed
                              ? Icon(
                                  Icons.restaurant_rounded,
                                  size: 28,
                                  color: Colors.white.withValues(alpha: 0.5),
                                )
                              : const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white70,
                                  ),
                                ),
                        ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: NytoGradients.photoScrim),
                ),
                // Tap zones: left third steps back, the rest steps forward.
                Row(
                  children: [
                    SizedBox(
                      width: box.maxWidth * 0.35,
                      child: Semantics(
                        button: true,
                        label: 'Previous clip',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _step(false),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Next clip',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _step(true),
                        ),
                      ),
                    ),
                  ],
                ),
                Positioned(
                  left: NytoSpace.sm,
                  right: NytoSpace.sm,
                  top: NytoSpace.sm,
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        for (var i = 0; i < _clips.length; i++) ...[
                          if (i > 0) const SizedBox(width: 3),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                NytoRadius.pill,
                              ),
                              child: LinearProgressIndicator(
                                value: i < _index
                                    ? 1
                                    : i == _index
                                    ? _progress
                                    : 0,
                                minHeight: 2,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.25,
                                ),
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: NytoSpace.md,
                  bottom: NytoSpace.md,
                  right: 72,
                  child: IgnorePointer(
                    child: Text(
                      'NYTO kitchens',
                      style: NytoText.label.copyWith(color: Colors.white),
                    ),
                  ),
                ),
                Positioned(
                  right: NytoSpace.xxs,
                  bottom: NytoSpace.xxs,
                  child: NytoIconButton(
                    icon: _paused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    tooltip: _paused ? 'Play' : 'Pause',
                    onDark: true,
                    size: 36,
                    onPressed: showVideo ? _togglePause : null,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
