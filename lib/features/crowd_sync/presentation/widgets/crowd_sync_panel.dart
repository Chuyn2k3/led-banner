import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

enum _CrowdSyncMode { host, join }

class CrowdSyncPanel extends ConsumerStatefulWidget {
  const CrowdSyncPanel({
    required this.onStartSyncedDisplay,
    this.onScanQrPressed,
    super.key,
  });

  final VoidCallback onStartSyncedDisplay;
  final VoidCallback? onScanQrPressed;

  @override
  ConsumerState<CrowdSyncPanel> createState() => _CrowdSyncPanelState();
}

class _CrowdSyncPanelState extends ConsumerState<CrowdSyncPanel> {
  _CrowdSyncMode _mode = _CrowdSyncMode.host;
  late final TextEditingController _roomCodeController;

  @override
  void initState() {
    super.initState();
    _roomCodeController = TextEditingController();
    if (ref.read(crowdSyncProvider).role == CrowdSyncRole.joiner) {
      _mode = _CrowdSyncMode.join;
    }
  }

  @override
  void dispose() {
    _roomCodeController.dispose();
    super.dispose();
  }

  Future<void> _openQrPasteDialog() async {
    final notifier = ref.read(crowdSyncProvider.notifier);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _QrPasteDialog(
        onSubmitPayload: notifier.ingestScannedQrPayload,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final syncState = ref.watch(crowdSyncProvider);
    final syncNotifier = ref.read(crowdSyncProvider.notifier);
    final bannerConfig = ref.watch(bannerSessionProvider);
    final isPro = ref.watch(isProEntitledProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CupertinoSlidingSegmentedControl<_CrowdSyncMode>(
          backgroundColor: theme.canvasPureBlack,
          thumbColor: theme.surfaceControl,
          groupValue: _mode,
          onValueChanged: (next) {
            if (next != null) setState(() => _mode = next);
          },
          children: {
            _CrowdSyncMode.host: _ModeSegmentLabel(label: l10n.syncHostMode),
            _CrowdSyncMode.join: _ModeSegmentLabel(label: l10n.syncJoinMode),
          },
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        switch (_mode) {
          _CrowdSyncMode.host => _HostSyncView(
              syncState: syncState,
              onSelectSlots: syncNotifier.setTotalSlots,
              onStartHosting: () {
                if (!isPro) {
                  unawaited(showProUnlockSheet(context));
                  return;
                }
                unawaited(syncNotifier.startHosting(config: bannerConfig));
              },
              onStartSyncedDisplay: widget.onStartSyncedDisplay,
              onLeave: () => unawaited(syncNotifier.stopSession()),
            ),
          _CrowdSyncMode.join => _JoinSyncView(
              syncState: syncState,
              roomCodeController: _roomCodeController,
              onJoinBle: () {
                if (!isPro) {
                  unawaited(showProUnlockSheet(context));
                  return;
                }
                unawaited(syncNotifier.joinViaBle(_roomCodeController.text));
              },
              onScanQr: () {
                if (!isPro) {
                  unawaited(showProUnlockSheet(context));
                  return;
                }
                (widget.onScanQrPressed ?? _openQrPasteDialog)();
              },
              onSelectSlot: syncNotifier.setSlotIndex,
              onStartSyncedDisplay: widget.onStartSyncedDisplay,
              onLeave: () => unawaited(syncNotifier.stopSession()),
            ),
        },
      ],
    );
  }
}

class _ModeSegmentLabel extends StatelessWidget {
  const _ModeSegmentLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: StudioTokens.minTapTarget),
      child: Center(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.textPrimary, fontSize: 13),
        ),
      ),
    );
  }
}

class _HostSyncView extends StatelessWidget {
  const _HostSyncView({
    required this.syncState,
    required this.onSelectSlots,
    required this.onStartHosting,
    required this.onStartSyncedDisplay,
    required this.onLeave,
  });

  final CrowdSyncState syncState;
  final ValueChanged<int> onSelectSlots;
  final VoidCallback onStartHosting;
  final VoidCallback onStartSyncedDisplay;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final isHosting = syncState.role == CrowdSyncRole.host;
    final transportLabel = syncState.transport == CrowdSyncTransport.ble
        ? l10n.syncTransportBle
        : l10n.syncTransportQr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SlotCountSelector(
          totalSlots: syncState.totalSlots,
          onSelectCount: onSelectSlots,
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        if (!isHosting)
          _SyncActionButton(
            icon: CupertinoIcons.antenna_radiowaves_left_right,
            label: l10n.syncStartHostAction,
            isPrimary: true,
            onPressed: onStartHosting,
          )
        else ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: StudioTokens.spaceSm,
            runSpacing: StudioTokens.spaceXs,
            children: [
              Text(
                l10n.syncRoomCodeLabel(syncState.roomCode),
                style: TextStyle(
                  color: theme.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              _StatusPill(label: transportLabel),
            ],
          ),
          const SizedBox(height: StudioTokens.spaceMd),
          Center(
            child: DynamicQrCard(
              data: syncState.currentQrPayload ?? '',
              size: 152,
              semanticLabel: l10n.syncRoomCodeLabel(syncState.roomCode),
            ),
          ),
          const SizedBox(height: StudioTokens.spaceMd),
          _SyncActionButton(
            icon: CupertinoIcons.play_fill,
            label: l10n.syncStartDisplayAction,
            isPrimary: true,
            onPressed: onStartSyncedDisplay,
          ),
          const SizedBox(height: StudioTokens.spaceSm),
          _SyncActionButton(
            icon: CupertinoIcons.xmark,
            label: l10n.syncLeaveAction,
            isPrimary: false,
            onPressed: onLeave,
          ),
        ],
      ],
    );
  }
}

class _JoinSyncView extends StatelessWidget {
  const _JoinSyncView({
    required this.syncState,
    required this.roomCodeController,
    required this.onJoinBle,
    required this.onScanQr,
    required this.onSelectSlot,
    required this.onStartSyncedDisplay,
    required this.onLeave,
  });

  final CrowdSyncState syncState;
  final TextEditingController roomCodeController;
  final VoidCallback onJoinBle;
  final VoidCallback onScanQr;
  final ValueChanged<int> onSelectSlot;
  final VoidCallback onStartSyncedDisplay;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final isJoinCalibrated =
        syncState.role == CrowdSyncRole.joiner && syncState.isCalibrated;
    final calibrationLabel = isJoinCalibrated
        ? l10n.syncQrReady
        : (syncState.calibratedQrFrames > 0
            ? l10n.syncQrCalibrating(syncState.calibratedQrFrames)
            : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RoomJoinRow(
          controller: roomCodeController,
          onJoinBle: onJoinBle,
        ),
        const SizedBox(height: StudioTokens.spaceSm),
        _SyncActionButton(
          icon: CupertinoIcons.qrcode_viewfinder,
          label: l10n.syncScanQrAction,
          isPrimary: false,
          onPressed: onScanQr,
        ),
        if (calibrationLabel != null) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          Text(
            calibrationLabel,
            style: TextStyle(
              color:
                  isJoinCalibrated ? theme.accentSignal : theme.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
        const SizedBox(height: StudioTokens.spaceMd),
        _SlotPositionSelector(
          totalSlots: syncState.totalSlots,
          selectedIndex: syncState.slotIndex,
          onSelectSlot: onSelectSlot,
        ),
        if (isJoinCalibrated) ...[
          const SizedBox(height: StudioTokens.spaceMd),
          _SyncActionButton(
            icon: CupertinoIcons.play_fill,
            label: l10n.syncStartDisplayAction,
            isPrimary: true,
            onPressed: onStartSyncedDisplay,
          ),
          const SizedBox(height: StudioTokens.spaceSm),
          _SyncActionButton(
            icon: CupertinoIcons.xmark,
            label: l10n.syncLeaveAction,
            isPrimary: false,
            onPressed: onLeave,
          ),
        ],
      ],
    );
  }
}

class _RoomJoinRow extends StatelessWidget {
  const _RoomJoinRow({
    required this.controller,
    required this.onJoinBle,
  });

  final TextEditingController controller;
  final VoidCallback onJoinBle;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    final field = TextField(
      controller: controller,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => onJoinBle(),
      style: TextStyle(
        color: theme.textPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      cursorColor: theme.accentSignal,
      decoration: InputDecoration(
        hintText: l10n.syncRoomCodeHint,
        hintStyle: TextStyle(color: theme.textSecondary, fontSize: 13),
        filled: true,
        fillColor: theme.surfaceControl,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: StudioTokens.radiusSm,
          borderSide: BorderSide(color: theme.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: StudioTokens.radiusSm,
          borderSide: BorderSide(color: theme.borderActive),
        ),
      ),
    );
    final joinButton = _SyncActionButton(
      icon: CupertinoIcons.bluetooth,
      label: l10n.syncJoinBleAction,
      isPrimary: true,
      onPressed: onJoinBle,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledText = MediaQuery.textScalerOf(context).scale(14);
        if (constraints.maxWidth < 300 || scaledText > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: StudioTokens.spaceSm),
              joinButton,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: StudioTokens.spaceSm),
            joinButton,
          ],
        );
      },
    );
  }
}

class _SlotCountSelector extends StatelessWidget {
  const _SlotCountSelector({
    required this.totalSlots,
    required this.onSelectCount,
  });

  final int totalSlots;
  final ValueChanged<int> onSelectCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: StudioTokens.spaceXs,
      runSpacing: StudioTokens.spaceXs,
      children: [
        for (var count = 2; count <= 8; count++)
          _SyncChip(
            label: l10n.syncSlotCountLabel(count),
            isSelected: totalSlots == count,
            onTap: () => onSelectCount(count),
          ),
      ],
    );
  }
}

class _SlotPositionSelector extends StatelessWidget {
  const _SlotPositionSelector({
    required this.totalSlots,
    required this.selectedIndex,
    required this.onSelectSlot,
  });

  final int totalSlots;
  final int selectedIndex;
  final ValueChanged<int> onSelectSlot;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: StudioTokens.spaceXs,
      runSpacing: StudioTokens.spaceXs,
      children: [
        for (var index = 0; index < totalSlots; index++)
          _SyncChip(
            label: l10n.syncSlotBadge(index + 1, totalSlots),
            isSelected: selectedIndex == index,
            onTap: () => onSelectSlot(index),
          ),
      ],
    );
  }
}

class _SyncChip extends StatelessWidget {
  const _SyncChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: Material(
        color: theme.surfaceControl,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusSm,
          side: BorderSide(
            color: isSelected ? theme.borderActive : theme.borderHairline,
          ),
        ),
        child: InkWell(
          borderRadius: StudioTokens.radiusSm,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: StudioTokens.minTapTarget,
              minHeight: StudioTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: StudioTokens.spaceMd,
              ),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isSelected) ...[
                      Icon(
                        CupertinoIcons.checkmark,
                        size: 12,
                        color: theme.textPrimary,
                      ),
                      const SizedBox(width: StudioTokens.spaceXs),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        color: isSelected
                            ? theme.textPrimary
                            : theme.textSecondary,
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceControl,
        borderRadius: StudioTokens.radiusPill,
        border: Border.all(color: theme.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceXs,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: theme.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SyncActionButton extends StatelessWidget {
  const _SyncActionButton({
    required this.icon,
    required this.label,
    required this.isPrimary,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isPrimary;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final bgColor = isPrimary ? theme.actionPrimaryBg : theme.surfaceControl;
    final fgColor = isPrimary ? theme.actionPrimaryFg : theme.textPrimary;

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusMd,
          side: isPrimary
              ? BorderSide.none
              : BorderSide(color: theme.borderHairline),
        ),
        child: InkWell(
          borderRadius: StudioTokens.radiusMd,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: StudioTokens.minTapTarget,
              minHeight: StudioTokens.minTapTarget,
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
                    Icon(icon, size: 15, color: fgColor),
                    const SizedBox(width: StudioTokens.spaceXs),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: fgColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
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

class _QrPasteDialog extends StatefulWidget {
  const _QrPasteDialog({required this.onSubmitPayload});

  final ValueChanged<String> onSubmitPayload;

  @override
  State<_QrPasteDialog> createState() => _QrPasteDialogState();
}

class _QrPasteDialogState extends State<_QrPasteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    widget.onSubmitPayload(_controller.text);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return AlertDialog(
      backgroundColor: theme.surfaceElevated,
      title: Text(
        l10n.syncScanQrAction,
        style: TextStyle(color: theme.textPrimary, fontSize: 16),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: TextStyle(color: theme.textPrimary, fontSize: 14),
        cursorColor: theme.accentSignal,
        decoration: InputDecoration(
          filled: true,
          fillColor: theme.surfaceControl,
          enabledBorder: OutlineInputBorder(
            borderRadius: StudioTokens.radiusSm,
            borderSide: BorderSide(color: theme.borderHairline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: StudioTokens.radiusSm,
            borderSide: BorderSide(color: theme.borderActive),
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: l10n.cancelAction,
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(CupertinoIcons.xmark, color: theme.textSecondary),
        ),
        _SyncActionButton(
          icon: CupertinoIcons.checkmark,
          label: l10n.syncScanQrAction,
          isPrimary: true,
          onPressed: _submit,
        ),
      ],
    );
  }
}
