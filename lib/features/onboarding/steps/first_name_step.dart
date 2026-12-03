import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/profile/profile_name.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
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
    final initial = ProfileName.real(widget.data.firstName) ?? '';
    _name = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _focus.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().length >= 2;

  bool get _ok => _valid && !_saving;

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
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException && error.message.trim().isNotEmpty
          ? error.message.trim()
          : 'We couldn’t save your name. Check your connection and try again.';
      setState(() => _error = message);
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
        label: 'Continue',
        loading: _saving,
        enabled: _valid,
        onPressed: _ok ? _go : null,
      ),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: NytoSpace.md),
        children: [
          const OnboardingTitle(
            'What’s your first name?',
            subtitle: 'It’s how you’ll appear to the people at your table.',
          ),
          const SizedBox(height: NytoSpace.xl),
          NytoReveal(
            index: 2,
            child: TextField(
              controller: _name,
              focusNode: _focus,
              autofocus: true,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.givenName],
              inputFormatters: [
                LengthLimitingTextInputFormatter(32),
                FilteringTextInputFormatter.allow(
                  RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ' -]"),
                ),
              ],
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _go(),
              style: NytoText.title3.copyWith(fontSize: 22),
              cursorColor: NytoColors.cta,
              decoration: const InputDecoration(
                hintText: 'First name',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_error != null)
            NytoErrorBanner(
              title: 'Name not saved',
              message: _error!,
              onRetry: _ok ? _go : null,
            )
          else
            Text(
              preview.isNotEmpty && !_valid
                  ? 'At least 2 letters.'
                  : 'You can change this later in your profile.',
              style: NytoText.caption,
            ),
          const SizedBox(height: NytoSpace.lg),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            child: _valid
                ? _TableCardPreview(key: const ValueKey('card'), name: preview)
                : const SizedBox.shrink(key: ValueKey('empty')),
          ),
        ],
      ),
    );
  }
}

/// How the name reads on a seat card — shows why we ask.
class _TableCardPreview extends StatelessWidget {
  const _TableCardPreview({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final initial = name.characters.first.toUpperCase();
    return Semantics(
      label: 'Preview: $name at the table',
      excludeSemantics: true,
      child: NytoCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: NytoColors.ctaTint,
                shape: BoxShape.circle,
              ),
              child: Text(
                initial,
                style: NytoText.title3.copyWith(color: NytoColors.ctaDeep),
              ),
            ),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.bodyStrong,
                  ),
                  const SizedBox(height: 2),
                  Text('Seat 3 · Dinner for six', style: NytoText.caption),
                ],
              ),
            ),
            const NytoTag('Preview', tone: NytoTagTone.outline, dense: true),
          ],
        ),
      ),
    );
  }
}
