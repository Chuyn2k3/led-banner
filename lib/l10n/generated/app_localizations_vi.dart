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
}
