import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_chat_screen.dart';

class MeetupPassScreen extends StatelessWidget {
  const MeetupPassScreen({
    super.key,
    required this.meetup,
    required this.registration,
  });

  final Meetup meetup;
  final MeetupRegistration registration;

  @override
  Widget build(BuildContext context) {
    final code = registration.checkInCode ?? '—';
    return Scaffold(
      backgroundColor: NytoColors.brandInk,
      body: Stack(
        children: [
          const NytoAmbientField(intense: true),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: NytoColors.cream.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  Text(
                    'You’re in',
                    style: GoogleFonts.dmSerifDisplay(
                      fontSize: 32,
                      color: NytoColors.cream,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    meetup.title,
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: NytoColors.cream.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 24),
                  NytoGlass.panel(
                    borderRadius: 22,
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DOOR CODE',
                          style: GoogleFonts.dmSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.6,
                            color: NytoColors.ctaSoft,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                code,
                                style: GoogleFonts.dmSerifDisplay(
                                  fontSize: 34,
                                  letterSpacing: 2,
                                  color: NytoColors.cream,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: code));
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Code copied'),
                                    backgroundColor: NytoColors.surface,
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.copy_rounded,
                                color: NytoColors.ctaSoft,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Exact location',
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: NytoColors.cream.withValues(alpha: 0.45),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          meetup.exactLocation ?? meetup.publicLocation,
                          style: GoogleFonts.dmSans(
                            fontSize: 15,
                            height: 1.4,
                            color: NytoColors.cream,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MeetupChatScreen(meetup: meetup),
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: NytoColors.cta,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'Open meetup chat',
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
                    ),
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
