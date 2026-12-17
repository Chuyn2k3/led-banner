import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitle => 'LED Studio';

  @override
  String get presetsAction => 'Mẫu lưu';

  @override
  String get proBadge => 'PRO';

  @override
  String get messagePlaceholder => 'Nhập nội dung chữ LED';

  @override
  String get displayAction => 'Trình chiếu';

  @override
  String get distanceNear => '3m';

  @override
  String get distanceMedium => '15m';

  @override
  String get distanceFar => '40m';

  @override
  String get distanceCustom => 'Tùy chỉnh';

  @override
  String get beatToggle => 'Nhịp nhạc';

  @override
  String get mirrorToggle => 'Lật gương';

  @override
  String get tabSurface => 'Bề mặt';

  @override
  String get tabCueList => 'Danh sách câu';

  @override
  String get tabSync => 'Ghép máy';

  @override
  String get surfaceRgbMatrix => 'RGB Matrix';

  @override
  String get surfaceSplitFlap => 'Bảng lật';

  @override
  String get surfaceNeonTube => 'Ống Neon';

  @override
  String get surfaceDotMask => 'Hạt hình học';

  @override
  String get shapeDiamond => 'Hình thoi';

  @override
  String get shapeStar => 'Ngôi sao';

  @override
  String get shapeHeart => 'Trái tim';

  @override
  String get directionLeft => 'Trái';

  @override
  String get directionRight => 'Phải';

  @override
  String get directionUp => 'Lên';

  @override
  String get directionDown => 'Xuống';

  @override
  String get directionStatic => 'Đứng yên';

  @override
  String get speedLabel => 'Tốc độ';

  @override
  String get densityLabel => 'Mật độ';

  @override
  String get colorLabel => 'Màu sắc';

  @override
  String get addCueAction => 'Thêm câu';

  @override
  String cueIndexBadge(int current, int total) {
    return 'Câu $current/$total';
  }

  @override
  String get holdToUnlockHint => 'Giữ 1.5s để mở khóa';

  @override
  String get lockNowAction => 'Khóa';

  @override
  String get exitStageAction => 'Xong';

  @override
  String get nextCueAction => 'Tiếp';

  @override
  String get prevCueAction => 'Lùi';

  @override
  String get syncPhaseTwoNotice =>
      'Đồng bộ nhiều máy không cần mạng sẽ mở ở Chặng 2.';

  @override
  String ledPreviewSemantics(String text) {
    return 'Khung xem trước bảng LED: $text';
  }

  @override
  String get clearMessageTooltip => 'Xóa nội dung';

  @override
  String get removeCueTooltip => 'Xóa câu';

  @override
  String ledColorLabel(String colorName) {
    return 'Màu LED: $colorName';
  }

  @override
  String get colorWhite => 'Trắng';

  @override
  String get colorMint => 'Xanh bạc hà';

  @override
  String get colorCyan => 'Xanh lơ';

  @override
  String get colorAmber => 'Vàng hổ phách';

  @override
  String get colorRed => 'Đỏ';

  @override
  String get colorMagenta => 'Hồng tím';

  @override
  String get beatFallbackNotice => 'Chưa có quyền Mic — Dùng chạm nhịp';

  @override
  String bpmReadout(int bpm) {
    return '$bpm BPM';
  }

  @override
  String get tapTempoAction => 'Chạm nhịp';

  @override
  String get beatMicPermissionNotice =>
      'Đã từ chối quyền Mic — Đang dùng chạm nhịp';

  @override
  String get openSettingsAction => 'Mở Cài đặt';

  @override
  String get syncHostMode => 'Máy chủ';

  @override
  String get syncJoinMode => 'Tham gia';

  @override
  String syncRoomCodeLabel(String code) {
    return 'Phòng $code';
  }

  @override
  String get syncRoomCodeHint => 'Mã phòng 4 ký tự';

  @override
  String syncSlotCountLabel(int count) {
    return '$count máy';
  }

  @override
  String syncSlotBadge(int current, int total) {
    return 'Vị trí $current/$total';
  }

  @override
  String get syncTransportBle => 'BLE Sẵn sàng';

  @override
  String get syncTransportQr => 'QR Quang học';

  @override
  String get syncStartHostAction => 'Tạo phiên ghép';

  @override
  String get syncJoinBleAction => 'Vào qua BLE';

  @override
  String get syncScanQrAction => 'Quét QR máy chủ';

  @override
  String get syncStartDisplayAction => 'Trình chiếu đồng bộ';

  @override
  String get syncLeaveAction => 'Ngắt ghép';

  @override
  String syncQrCalibrating(int frames) {
    return 'Đang khớp QR $frames/3';
  }

  @override
  String get syncQrReady => 'Đã khớp đồng bộ';

  @override
  String get syncFailureBleUnavailable =>
      'Bluetooth không khả dụng — đã chuyển sang QR quang học';

  @override
  String get syncFailureCameraPermissionDenied =>
      'Chưa cấp quyền Camera — nhập mã phòng 4 ký tự hoặc bật Camera trong Cài đặt';

  @override
  String get syncFailureInvalidQrPayload =>
      'Mã QR không hợp lệ — hãy quét mã từ máy chủ LED Studio';

  @override
  String get syncFailureUnsupportedProtocolVersion =>
      'Phiên bản QR không hỗ trợ — hãy cập nhật ứng dụng trên cả hai máy';

  @override
  String get syncFailureCalibrationTimeout =>
      'Hết thời gian hiệu chuẩn — hãy lại gần máy chủ và thử lại';

  @override
  String get cancelAction => 'Hủy';

  @override
  String get templatesTab => 'Mẫu sẵn';

  @override
  String get savedTab => 'Đã lưu';

  @override
  String get saveCurrentAction => 'Lưu bảng này';

  @override
  String get noSavedBannersYet => 'Chưa có bảng lưu nào';

  @override
  String get pinAction => 'Ghim';

  @override
  String get unpinAction => 'Bỏ ghim';

  @override
  String get deleteAction => 'Xóa';

  @override
  String get exportAction => 'Xuất MP4';

  @override
  String get exportTitle => 'Xuất Video MP4';

  @override
  String get resolution720pFree => '720p 60fps (Miễn phí)';

  @override
  String get resolution1080pPro => '1080p 60fps Sạch (Pro)';

  @override
  String exportingProgress(int percent) {
    return 'Đang kết xuất $percent%';
  }

  @override
  String get exportCompleted => 'Video đã sẵn sàng';

  @override
  String get shareVideoAction => 'Chia sẻ Video';

  @override
  String get proUnlockTitle => 'LED Studio Pro';

  @override
  String get proLifetimeAction => 'Mở khóa Pro Trọn đời';

  @override
  String get restorePurchasesAction => 'Khôi phục Giao dịch';

  @override
  String get watchVideoFor24hAction => 'Xem video ngắn mở thử Pro 24h';

  @override
  String get proActiveBadge => 'Đã kích hoạt Pro Trọn đời';

  @override
  String get pro24hActiveBadge => 'Đang dùng thử Pro 24h';

  @override
  String get freeLimitReached => 'Bản miễn phí cho phép lưu tối đa 5 bảng';

  @override
  String get templateAirportTitle => 'Đón khách Sân bay';

  @override
  String get templateConcertTitle => 'Cổ vũ Concert';

  @override
  String get templateCarTitle => 'Kính ô tô HUD';

  @override
  String get templateCafeTitle => 'Gọi đồ Quầy bar';

  @override
  String get persistActionFailed => 'Không thể cập nhật danh sách bảng lưu';

  @override
  String get exportStorageInsufficientError =>
      'Không đủ dung lượng bộ nhớ để xuất video';

  @override
  String get exportEncoderUnavailableError =>
      'Thiết bị không hỗ trợ bộ mã hóa video';

  @override
  String get exportCancelledNotice => 'Đã hủy xuất video';

  @override
  String get iapCancelledError => 'Đã hủy giao dịch';

  @override
  String get iapUnavailableError =>
      'Mua hàng trong ứng dụng hiện không khả dụng';

  @override
  String get iapPurchaseFailedError => 'Không thể hoàn tất giao dịch';

  @override
  String get restoreNotFoundNotice => 'Không tìm thấy giao dịch Pro trước đó';

  @override
  String get closeAction => 'Đóng';

  @override
  String get earlyAccessBadge => 'Miễn phí sớm';

  @override
  String get proComingSoonTitle => 'Gói Pro sắp ra mắt';

  @override
  String get proComingSoonBody =>
      'Toàn bộ hiệu ứng LED, Nhịp nhạc, Đồng bộ nhiều máy, lưu không giới hạn và xuất video 1080p sạch đang mở miễn phí giai đoạn ra mắt. Gói Pro sẽ sớm ra mắt.';

  @override
  String get resolution720p => '720p 60fps';

  @override
  String get resolution1080p => '1080p 60fps Sạch';
}
