import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/domain/meetup.dart';

class MeetupChatScreen extends StatefulWidget {
  const MeetupChatScreen({super.key, required this.meetup});

  final Meetup meetup;

  @override
  State<MeetupChatScreen> createState() => _MeetupChatScreenState();
}

class _MeetupChatScreenState extends State<MeetupChatScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await meetupsApi.messages(widget.meetup.id);
      if (!mounted) return;
      setState(() {
        _messages = rows;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load chat.';
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await meetupsApi.sendMessage(meetupId: widget.meetup.id, body: text);
      _controller.clear();
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: NytoColors.primaryCta),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NytoColors.brandInk,
      appBar: AppBar(
        backgroundColor: NytoColors.brandInk,
        foregroundColor: NytoColors.cream,
        title: Text(
          widget.meetup.title,
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      body: Column(
        children: [
          if (_loading)
            const LinearProgressIndicator(minHeight: 2, color: NytoColors.cta)
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: GoogleFonts.dmSans(color: NytoColors.cream.withValues(alpha: 0.6)),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                itemCount: _messages.length,
                itemBuilder: (context, i) {
                  final m = _messages[i];
                  final sender = m['sender'];
                  final name = sender is Map
                      ? (sender['firstName'] as String? ??
                          sender['fullName'] as String? ??
                          'Guest')
                      : 'Guest';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: GoogleFonts.dmSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: NytoColors.ctaSoft,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          m['body'] as String? ?? '',
                          style: GoogleFonts.dmSans(
                            fontSize: 14,
                            height: 1.4,
                            color: NytoColors.cream,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (!_loading && _error == null)
            const SizedBox.shrink()
          else
            const Spacer(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      style: GoogleFonts.dmSans(color: NytoColors.cream),
                      decoration: InputDecoration(
                        hintText: 'Message the group…',
                        hintStyle: GoogleFonts.dmSans(
                          color: NytoColors.cream.withValues(alpha: 0.35),
                        ),
                        filled: true,
                        fillColor: NytoColors.cream.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    style: IconButton.styleFrom(backgroundColor: NytoColors.cta),
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
