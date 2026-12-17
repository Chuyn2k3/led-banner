import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_codec.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

enum _CrowdSyncMode { host, join }

typedef _CrowdSyncUiSummary = ({
  CrowdSyncRole role,
  CrowdSyncTransport transport,
  String roomCode,
  int totalSlots,
  int slotIndex,
  bool isCalibrated,
  int calibratedQrFrames,
  CrowdSyncFailure? failure,
  bool isAdvertising,
  bool isConnecting,
});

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

  Future<void> _startCameraOrPasteFallback() async {
    final result =
        await ref.read(crowdSyncProvider.notifier).startCameraQrScan();
    if (!mounted) return;
    if (result case Ok(value: false)) {
      await _openQrPasteDialog();
    }
  }

  Widget _buildModeContent({
    required _CrowdSyncUiSummary syncSummary,
    required CrowdSyncNotifier syncNotifier,
    required bool isPro,
  }) {
    return switch (_mode) {
      _CrowdSyncMode.host => _HostSyncView(
          syncSummary: syncSummary,
          onSelectSlots: syncNotifier.setTotalSlots,
          onStartHosting: () {
            if (!isPro) {
              unawaited(showProUnlockSheet(context));
              return;
            }
            unawaited(
              syncNotifier.startHosting(
                config: ref.read(bannerSessionProvider),
              ),
            );
          },
          onStartSyncedDisplay: widget.onStartSyncedDisplay,
          onLeave: () => unawaited(syncNotifier.stopSession()),
        ),
      _CrowdSyncMode.join => _JoinSyncView(
          syncSummary: syncSummary,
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
            if (widget.onScanQrPressed case final customHandler?) {
              customHandler();
              return;
            }
            unawaited(_startCameraOrPasteFallback());
          },
          onSelectSlot: syncNotifier.setSlotIndex,
          onStartSyncedDisplay: widget.onStartSyncedDisplay,
          onLeave: () => unawaited(syncNotifier.stopSession()),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final syncSummary = ref.watch(
      crowdSyncProvider.select(
        (s) => (
          role: s.role,
          transport: s.transport,
          roomCode: s.roomCode,
          totalSlots: s.totalSlots,
          slotIndex: s.slotIndex,
          isCalibrated: s.isCalibrated,
          calibratedQrFrames: s.calibratedQrFrames,
          failure: s.failure,
          isAdvertising: s.isAdvertising,
          isConnecting: s.isConnecting,
        ),
      ),
    );
    final syncNotifier = ref.read(crowdSyncProvider.notifier);
    final isPro = ref.watch(isProEntitledProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ModeSegmentedBar(
          activeMode: _mode,
          hostLabel: l10n.syncHostMode,
          joinLabel: l10n.syncJoinMode,
          onChanged: (next) => setState(() => _mode = next),
        ),
        if (syncSummary.failure case final failure?) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          _SyncFailureBanner(
            failure: failure,
            onOpenSettings: () => unawaited(
              ref.read(displayHardwareGatewayProvider).openAppSettings(),
            ),
          ),
        ],
        const SizedBox(height: StudioTokens.spaceMd),
        _buildModeContent(
          syncSummary: syncSummary,
          syncNotifier: syncNotifier,
          isPro: isPro,
        ),
      ],
    );
  }
}

String _localizedSyncFailure(
  AppLocalizations l10n,
  CrowdSyncFailure failure,
) {
  return switch (failure) {
    BleUnavailable() => l10n.syncFailureBleUnavailable,
    CameraPermissionDenied() => l10n.syncFailureCameraPermissionDenied,
    InvalidQrPayload() => l10n.syncFailureInvalidQrPayload,
    UnsupportedProtocolVersion() => l10n.syncFailureUnsupportedProtocolVersion,
    CalibrationTimeout() => l10n.syncFailureCalibrationTimeout,
  };
}

class _SyncFailureBanner extends StatelessWidget {
  const _SyncFailureBanner({
    required this.failure,
    required this.onOpenSettings,
  });

  final CrowdSyncFailure failure;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final message = _localizedSyncFailure(l10n, failure);
    final showSettings =
        failure is CameraPermissionDenied || failure is BleUnavailable;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceControl,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(color: theme.borderHairline),
        boxShadow: StudioTokens.cardElevationShadows,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  CupertinoIcons.exclamationmark_triangle,
                  size: 16,
                  color: theme.textSecondary,
                ),
                const SizedBox(width: StudioTokens.spaceSm),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: theme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            if (showSettings) ...[
              const SizedBox(height: StudioTokens.spaceXs),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _SyncActionButton(
                  icon: CupertinoIcons.gear,
                  label: l10n.openSettingsAction,
                  isPrimary: false,
                  onPressed: onOpenSettings,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModeSegmentedBar extends StatelessWidget {
  const _ModeSegmentedBar({
    required this.activeMode,
    required this.hostLabel,
    required this.joinLabel,
    required this.onChanged,
  });

  final _CrowdSyncMode activeMode;
  final String hostLabel;
  final String joinLabel;
  final ValueChanged<_CrowdSyncMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfacePrimary,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(color: theme.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(4),
        child: Row(
          children: [
            Expanded(
              child: _ModeSegmentButton(
                label: hostLabel,
                isSelected: activeMode == _CrowdSyncMode.host,
                onTap: () => onChanged(_CrowdSyncMode.host),
              ),
            ),
            Expanded(
              child: _ModeSegmentButton(
                label: joinLabel,
                isSelected: activeMode == _CrowdSyncMode.join,
                onTap: () => onChanged(_CrowdSyncMode.join),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeSegmentButton extends StatelessWidget {
  const _ModeSegmentButton({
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
        color: isSelected ? theme.accentSurfaceTint : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusSm,
          side: BorderSide(
            color: isSelected ? theme.borderActive : Colors.transparent,
          ),
        ),
        child: InkWell(
          borderRadius: StudioTokens.radiusSm,
          onTap: onTap,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(minHeight: StudioTokens.minTapTarget),
            child: ExcludeSemantics(
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSelected ? theme.textPrimary : theme.textSecondary,
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HostSyncView extends StatelessWidget {
  const _HostSyncView({
    required this.syncSummary,
    required this.onSelectSlots,
    required this.onStartHosting,
    required this.onStartSyncedDisplay,
    required this.onLeave,
  });

  final _CrowdSyncUiSummary syncSummary;
  final ValueChanged<int> onSelectSlots;
  final VoidCallback onStartHosting;
  final VoidCallback onStartSyncedDisplay;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final isHosting = syncSummary.role == CrowdSyncRole.host;
    final transportLabel = syncSummary.transport == CrowdSyncTransport.ble
        ? l10n.syncTransportBle
        : l10n.syncTransportQr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SlotCountSelector(
          totalSlots: syncSummary.totalSlots,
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
                l10n.syncRoomCodeLabel(syncSummary.roomCode),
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
          _LiveQrCardSlot(roomCode: syncSummary.roomCode),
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

class _LiveQrCardSlot extends ConsumerWidget {
  const _LiveQrCardSlot({required this.roomCode});

  final String roomCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final qrPayload = ref.watch(
      crowdSyncProvider.select((s) => s.currentQrPayload),
    );
    return Center(
      child: DynamicQrCard(
        data: qrPayload ?? '',
        size: 152,
        semanticLabel: l10n.syncRoomCodeLabel(roomCode),
      ),
    );
  }
}

class _JoinSyncView extends StatelessWidget {
  const _JoinSyncView({
    required this.syncSummary,
    required this.roomCodeController,
    required this.onJoinBle,
    required this.onScanQr,
    required this.onSelectSlot,
    required this.onStartSyncedDisplay,
    required this.onLeave,
  });

  final _CrowdSyncUiSummary syncSummary;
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
        syncSummary.role == CrowdSyncRole.joiner && syncSummary.isCalibrated;
    final calibrationLabel = isJoinCalibrated
        ? l10n.syncQrReady
        : (syncSummary.calibratedQrFrames > 0
            ? l10n.syncQrCalibrating(syncSummary.calibratedQrFrames)
            : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RoomJoinRow(
          controller: roomCodeController,
          isConnecting: syncSummary.isConnecting,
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
          totalSlots: syncSummary.totalSlots,
          selectedIndex: syncSummary.slotIndex,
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
    required this.isConnecting,
    required this.onJoinBle,
  });

  final TextEditingController controller;
  final bool isConnecting;
  final VoidCallback onJoinBle;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    final field = TextField(
      controller: controller,
      maxLength: CrowdSyncPayloadCodec.roomCodeLength,
      buildCounter:
          (_, {required currentLength, required isFocused, maxLength}) => null,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
        LengthLimitingTextInputFormatter(
          CrowdSyncPayloadCodec.roomCodeLength,
        ),
        TextInputFormatter.withFunction((oldValue, newValue) {
          final upper = newValue.text.toUpperCase();
          return upper == newValue.text
              ? newValue
              : newValue.copyWith(
                  text: upper,
                  selection: newValue.selection,
                );
        }),
      ],
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.done,
      onSubmitted: isConnecting ? null : (_) => onJoinBle(),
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
          borderRadius: StudioTokens.radiusMd,
          borderSide: BorderSide(color: theme.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: StudioTokens.radiusMd,
          borderSide: BorderSide(color: theme.borderActive, width: 1.5),
        ),
      ),
    );
    final joinButton = _SyncActionButton(
      icon: CupertinoIcons.bluetooth,
      label: l10n.syncJoinBleAction,
      isPrimary: true,
      isLoading: isConnecting,
      onPressed: isConnecting ? null : onJoinBle,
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
        color: isSelected ? theme.accentSurfaceTint : theme.surfaceControl,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusMd,
          side: BorderSide(
            color: isSelected ? theme.borderActive : theme.borderHairline,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: StudioTokens.radiusMd,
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
                        color: theme.accentSignal,
                      ),
                      const SizedBox(width: StudioTokens.spaceXs),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: isSelected
                              ? theme.textPrimary
                              : theme.textSecondary,
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()],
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.accentSurfaceTint,
        borderRadius: StudioTokens.radiusPill,
        border: Border.all(color: theme.borderActive),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceXs,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: theme.accentSignal,
            fontSize: 12,
            fontWeight: FontWeight.w700,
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
    this.isLoading = false,
  });

  final IconData icon;
  final String label;
  final bool isPrimary;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final isEnabled = onPressed != null && !isLoading;
    final bgColor = isPrimary ? theme.actionPrimaryBg : theme.surfaceControl;
    final fgColor = isPrimary ? theme.actionPrimaryFg : theme.textPrimary;
    final radius = isPrimary ? StudioTokens.radiusPill : StudioTokens.radiusMd;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: label,
      child: Opacity(
        opacity: isEnabled ? 1.0 : 0.6,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: isPrimary
                ? StudioTokens.primaryGlowShadows
                : StudioTokens.cardElevationShadows,
          ),
          child: Material(
            color: bgColor,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: isPrimary
                  ? BorderSide.none
                  : BorderSide(color: theme.borderHairline),
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: isEnabled ? onPressed : null,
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
                        if (isLoading)
                          SizedBox(
                            width: 15,
                            height: 15,
                            child: CupertinoActivityIndicator(
                              radius: 7.5,
                              color: fgColor,
                            ),
                          )
                        else
                          Icon(icon, size: 15, color: fgColor),
                        const SizedBox(width: StudioTokens.spaceXs),
                        Flexible(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: fgColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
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
        ),
      ),
    );
  }
}

class _QrPasteDialog extends ConsumerStatefulWidget {
  const _QrPasteDialog({required this.onSubmitPayload});

  final Result<void, CrowdSyncFailure> Function(String) onSubmitPayload;

  @override
  ConsumerState<_QrPasteDialog> createState() => _QrPasteDialogState();
}

class _QrPasteDialogState extends ConsumerState<_QrPasteDialog> {
  late final TextEditingController _controller;
  CrowdSyncFailure? _inlineFailure;
  bool _hasPopped = false;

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

  void _popIfMounted() {
    if (_hasPopped || !mounted) return;
    _hasPopped = true;
    Navigator.of(context).pop();
  }

  void _submit() {
    final result = widget.onSubmitPayload(_controller.text);
    switch (result) {
      case Ok():
        _controller.clear();
        if (_inlineFailure != null) {
          setState(() => _inlineFailure = null);
        }
        final syncState = ref.read(crowdSyncProvider);
        if (syncState.role == CrowdSyncRole.joiner && syncState.isCalibrated) {
          _popIfMounted();
        }
      case Err(:final failure):
        setState(() => _inlineFailure = failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final (calibratedFrames, isCalibrated) = ref.watch(
      crowdSyncProvider.select((s) => (s.calibratedQrFrames, s.isCalibrated)),
    );

    ref.listen(
      crowdSyncProvider.select((s) => (s.role, s.isCalibrated)),
      (previous, next) {
        if (next.$1 == CrowdSyncRole.joiner && next.$2 && previous != next) {
          _popIfMounted();
        }
      },
    );

    return AlertDialog(
      backgroundColor: theme.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: StudioTokens.radiusLg,
        side: BorderSide(color: theme.borderHairline),
      ),
      scrollable: true,
      title: Text(
        l10n.syncScanQrAction,
        style: TextStyle(color: theme.textPrimary, fontSize: 16),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isCalibrated
                ? l10n.syncQrReady
                : l10n.syncQrCalibrating(calibratedFrames),
            style: TextStyle(
              color: isCalibrated ? theme.accentSignal : theme.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: StudioTokens.spaceSm),
          TextField(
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
          if (_inlineFailure case final failure?) ...[
            const SizedBox(height: StudioTokens.spaceSm),
            Text(
              _localizedSyncFailure(l10n, failure),
              style: TextStyle(
                color: theme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
      actions: [
        IconButton(
          tooltip: l10n.cancelAction,
          onPressed: _popIfMounted,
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
