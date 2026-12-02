import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

class FirstNameStep extends StatefulWidget {
  const FirstNameStep({
    super.key,
    required this.data,
    required this.onContinue,
    this.allowBack = true,
  });

  final OnboardingData data;
  final VoidCallback onContinue;
  /// False at the post-auth root — Back must not invent an auth history.
  final bool allowBack;

  @override
  State<FirstNameStep> createState() => _FirstNameStepState();
}

class _FirstNameStepState extends State<FirstNameStep> {
  late final TextEditingController _name;
  final FocusNode _focus = FocusNode();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.data.firstName);
  }

  @override
  void dispose() {
    _focus.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _ok => _name.text.trim().length >= 2 && !_saving;

  Future<void> _go() async {
    if (!_ok) return;
    FocusScope.of(context).unfocus();
    final name = _name.text.trim();
    widget.data.firstName = name;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await ProfileName.save(name);
      widget.data.firstName = saved;
      if (!mounted) return;
      widget.onContinue();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not save your name. Try again.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (isCurrent && _saving) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if ((ModalRoute.of(context)?.isCurrent ?? false) && _saving) {
          setState(() => _saving = false);
        }
      });
    }

    final preview = _name.text.trim();

    return OnboardingScaffold(
      step: 5,
      totalSteps: OnboardingData.totalSteps,
      showBack: widget.allowBack,
      resizeForKeyboard: true,
      footer: NytoPrimaryButton(
        label: _saving ? 'Saving…' : 'Continue',
        enabled: _ok,
        onPressed: _ok ? _go : null,
      ),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          const OnboardingTitle(
            'What should we call you?',
            subtitle: 'Just your first name — how it shows on your table card.',
          ),
          const SizedBox(height: 24),
          // Crisp elevated input card
          NytoGlass.panel(
            borderRadius: 20,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: TextField(
              controller: _name,
              focusNode: _focus,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                LengthLimitingTextInputFormatter(32),
                FilteringTextInputFormatter.allow(
                  RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ' -]"),
                ),
              ],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _go(),
              style: GoogleFonts.dmSans(
                color: NytoColors.headline,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
              cursorColor: NytoColors.cta,
              decoration: InputDecoration(
                border: InputBorder.none,
                labelText: 'First name',
                labelStyle: GoogleFonts.dmSans(
                  color: NytoColors.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                hintText: 'e.g. Aarav, Priya, Sai',
                hintStyle: GoogleFonts.dmSans(
                  color: NytoColors.muted.withValues(alpha: 0.6),
                  fontSize: 18,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _error ?? 'At least 2 letters. You can change this anytime.',
            style: GoogleFonts.dmSans(
              fontSize: 12.5,
              color: _error != null ? NytoColors.danger : NytoColors.muted,
            ),
          ),
          const SizedBox(height: 18),
          // Subtle, breathable live greeting (never overflows with keyboard)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: preview.length >= 2
                ? Container(
                    key: const ValueKey('greeting'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: NytoColors.ctaTint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.waving_hand_rounded,
                          size: 18,
                          color: NytoColors.cta,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Nice to meet you, $preview.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: NytoColors.headline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('empty')),
          ),
        ],
      ),
    );
  }
}
