import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_control_card.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_quick_strip.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StudioScreen extends ConsumerStatefulWidget {
  const StudioScreen({super.key});

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(
      text: ref.read(bannerSessionProvider).activeText,
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _syncTextController(String nextText) {
    if (_textController.text == nextText) return;
    _textController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
  }

  void _openStage() {
    FocusScope.of(context).unfocus();
    context.push('/stage');
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final config = ref.watch(bannerSessionProvider);
    final shaders = ref.watch(shaderBundleProvider);
    final notifier = ref.read(bannerSessionProvider.notifier);

    ref.listen<String>(
      bannerSessionProvider.select((c) => c.activeText),
      (_, next) => _syncTextController(next),
    );

    return Scaffold(
      backgroundColor: theme.surfacePrimary,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StudioHeader(
                    currentCue: config.activeCueIndex + 1,
                    totalCues: config.cues.length,
                  ),
                  const SizedBox(height: StudioTokens.spaceMd),
                  _StudioPreviewCard(config: config, shaders: shaders),
                  const SizedBox(height: StudioTokens.spaceMd),
                  _MessageComposerBar(
                    controller: _textController,
                    onTextChanged: notifier.updateActiveCueText,
                    onClear: () {
                      _syncTextController('');
                      notifier.updateActiveCueText('');
                    },
                    onDisplayPressed: _openStage,
                  ),
                  const SizedBox(height: StudioTokens.spaceMd),
                  StudioQuickStrip(
                    distancePreset: config.distancePreset,
                    isBeatActive: config.isBeatReactive,
                    isMirrorActive: config.isMirrored,
                    onCycleDistance: notifier.cycleDistancePreset,
                    onToggleBeat: notifier.toggleBeatReactive,
                    onToggleMirror: notifier.toggleMirror,
                  ),
                  const SizedBox(height: StudioTokens.spaceMd),
                  StudioControlCard(onCueSelected: _syncTextController),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioHeader extends StatelessWidget {
  const _StudioHeader({
    required this.currentCue,
    required this.totalCues,
  });

  final int currentCue;
  final int totalCues;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: StudioTokens.spaceSm,
        runSpacing: StudioTokens.spaceXs,
        children: [
          Text(
            l10n.appTitle,
            style: TextStyle(
              color: theme.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: StudioTokens.spaceXs,
            runSpacing: StudioTokens.spaceXs,
            children: [
              if (totalCues > 1)
                _HeaderPill(
                  label: l10n.cueIndexBadge(currentCue, totalCues),
                  textColor: theme.textSecondary,
                  borderColor: theme.borderHairline,
                ),
              _HeaderPill(
                label: l10n.proBadge,
                textColor: theme.textPrimary,
                borderColor: theme.borderActive,
                fontWeight: FontWeight.w700,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({
    required this.label,
    required this.textColor,
    required this.borderColor,
    this.fontWeight = FontWeight.w500,
  });

  final String label;
  final Color textColor;
  final Color borderColor;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusPill,
        border: Border.all(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceXs,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: textColor,
            fontSize: 12,
            fontWeight: fontWeight,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _StudioPreviewCard extends StatelessWidget {
  const _StudioPreviewCard({
    required this.config,
    required this.shaders,
  });

  final BannerConfig config;
  final ShaderBundle? shaders;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.canvasPureBlack,
        borderRadius: StudioTokens.radiusLg,
        border: Border.all(color: theme.borderHairline),
      ),
      child: ClipRRect(
        borderRadius: StudioTokens.radiusLg,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: OpticalLedView(
            config: config,
            shaderBundle: shaders,
          ),
        ),
      ),
    );
  }
}

class _MessageComposerBar extends StatelessWidget {
  const _MessageComposerBar({
    required this.controller,
    required this.onTextChanged,
    required this.onClear,
    required this.onDisplayPressed,
  });

  final TextEditingController controller;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onClear;
  final VoidCallback onDisplayPressed;

  @override
  Widget build(BuildContext context) {
    final textField = _BannerTextField(
      controller: controller,
      onTextChanged: onTextChanged,
      onClear: onClear,
      onSubmitted: onDisplayPressed,
    );
    final displayButton = _DisplayActionButton(onPressed: onDisplayPressed);

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledText = MediaQuery.textScalerOf(context).scale(14);
        final useVertical = constraints.maxWidth < 340 || scaledText > 20;

        if (useVertical) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              textField,
              const SizedBox(height: StudioTokens.spaceSm),
              displayButton,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: textField),
            const SizedBox(width: StudioTokens.spaceSm),
            displayButton,
          ],
        );
      },
    );
  }
}

class _BannerTextField extends StatelessWidget {
  const _BannerTextField({
    required this.controller,
    required this.onTextChanged,
    required this.onClear,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onClear;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return TextField(
      controller: controller,
      onChanged: onTextChanged,
      onSubmitted: (_) => onSubmitted(),
      textInputAction: TextInputAction.go,
      style: TextStyle(
        color: theme.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      cursorColor: theme.accentSignal,
      decoration: InputDecoration(
        hintText: l10n.messagePlaceholder,
        hintStyle: TextStyle(color: theme.textSecondary, fontSize: 15),
        filled: true,
        fillColor: theme.surfaceElevated,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: StudioTokens.radiusMd,
          borderSide: BorderSide(color: theme.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: StudioTokens.radiusMd,
          borderSide: BorderSide(color: theme.borderActive),
        ),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            if (value.text.isEmpty) return const SizedBox.shrink();
            return IconButton(
              tooltip: l10n.clearMessageTooltip,
              icon: Icon(
                CupertinoIcons.xmark_circle_fill,
                size: 18,
                color: theme.textSecondary,
              ),
              onPressed: onClear,
            );
          },
        ),
      ),
    );
  }
}

class _DisplayActionButton extends StatelessWidget {
  const _DisplayActionButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return Semantics(
      button: true,
      label: l10n.displayAction,
      child: Material(
        color: theme.actionPrimaryBg,
        borderRadius: StudioTokens.radiusMd,
        child: InkWell(
          borderRadius: StudioTokens.radiusMd,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: StudioTokens.minTapTarget,
              minWidth: StudioTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: StudioTokens.spaceMd,
                vertical: StudioTokens.spaceSm,
              ),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      CupertinoIcons.play_fill,
                      size: 15,
                      color: theme.actionPrimaryFg,
                    ),
                    const SizedBox(width: StudioTokens.spaceXs),
                    Text(
                      l10n.displayAction,
                      style: TextStyle(
                        color: theme.actionPrimaryFg,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
