# Đặc tả Thiết kế: LED Banner Pro Studio (Flutter iOS & Android)

- **Ngày lập:** 2026-12-17
- **Nền tảng mục tiêu:** Flutter (iOS & Android, hỗ trợ màn hình 60Hz–120Hz ProMotion/LTPO)
- **Định vị sản phẩm:** Universal Pro LED Studio — mở gõ chạy chữ ngay trong 2 giây cho nhu cầu thực tế, tích hợp engine LED quang học 120fps và công cụ sân khấu/đồng bộ nhiều máy chuyên sâu
- **Phong cách thẩm mỹ:** Apple Dark Studio (iOS Clean Minimalist — không dùng icon emoji trong giao diện, bề mặt trung tính tối giản tôn vinh ánh sáng bảng LED)
- **Mô hình thương mại:** Freemium + Mở khóa Pro trọn đời 1 lần (One-time Lifetime Unlock) + Xem 1 Rewarded Ad tùy chọn để dùng thử Pro 24 giờ (tuyệt đối không có banner hoặc quảng cáo tự bật chèn ngang)

---

## 1. Bối cảnh Thị trường & Mục tiêu Đột phá

Khảo sát các ứng dụng LED Banner phổ biến hiện nay (*LED Banner Pro*, *Ledsy*, *Edge Lighting LED Scroller*) cho thấy 4 điểm yếu cốt lõi:
1. **Rườm rà khi cần gấp:** Giao diện nhiều thanh trượt rời rạc và quảng cáo toàn màn hình cản trở người dùng lúc cần giơ biển ngay tại sân bay, xe taxi hoặc quán ồn.
2. **Hiệu ứng LED thiếu chiều sâu quang học:** Phần lớn chỉ vẽ chữ thường đè dưới một lớp mặt nạ chấm đen tĩnh, không có độ tán xạ ánh sáng (sub-pixel bloom) của bóng LED thật.
3. **Đơn độc một thiết bị:** Đi cổ vũ theo nhóm nhưng chưa có giải pháp ghép nhiều điện thoại thành một dải bảng LED dài hoạt động ổn định khi mất mạng di động tại sân vận động đông người.
4. **Dễ chạm nhầm khi cầm giơ cao:** Chưa có cơ chế khóa cảm ứng sân khấu kết hợp đổi câu cổ vũ bằng nút cứng vật lý hoặc lắc cổ tay.

**LED Banner Pro Studio** giải quyết triệt để 4 khoảng trống trên thông qua:
- Bố cục **Live Studio Dọc** tối ưu thao tác 1 tay dưới 2 giây, chuyển sang **Fullscreen Stage Player Ngang** bằng một chạm.
- Lõi đồ họa **2-Pass Hybrid Impeller Fragment Shader 120fps** hỗ trợ hoàn hảo mọi dấu Tiếng Việt và bộ ký tự Unicode.
- Trọn bộ **6 tính năng đột phá**: True Optical Shaders, Smart Distance Auto-Tune, Stage Touch-Lock & Cue-List vật lý, Audio Beat-Reactive trên RAM, Offline Crowd-Sync (BLE + Dynamic QR), và Car Window HUD Mirror Mode.

---

## 2. Hệ thống Thiết kế: iOS Clean Dark Studio

Toàn bộ giao diện tuân thủ ngôn ngữ tối giản của dòng ứng dụng chuyên nghiệp trên iOS (*Final Cut Camera*, *Halide*):

### 2.1. Quy chuẩn Thị giác & Iconography
- **Không sử dụng Emoji trong giao diện (Zero-Emoji UI Chrome):** Nghiêm cấm dùng ký tự emoji làm biểu tượng nút bấm, thẻ trạng thái hay tiêu đề mục. Toàn bộ icon giao diện dùng bộ vector đơn sắc nét mảnh `1.5px` (`CupertinoIcons` hoặc `Lucide`) đi kèm nhãn chữ ngắn gọn. (Người dùng vẫn có thể gõ bất kỳ ký tự Unicode/emoji nào vào nội dung chữ chạy trên bảng LED nếu muốn).
- **Bảng Token Màu sắc (`lib/theme/`):**
  - `canvasPureBlack` (`#000000`): Nền trình chiếu OLED tuyệt đối (tắt hoàn toàn điểm ảnh vùng tối, tiết kiệm pin và chống lóa kính xe đêm).
  - `surfacePrimary` (`#121214`): Nền màn hình Studio.
  - `surfaceElevated` (`#1C1C1E`): Thẻ nhóm điều khiển chuẩn iOS Dark Grouped.
  - `surfaceControl` (`#2C2C2E`): Ô nhập liệu, nút chọn phân đoạn (segmented control) và chip đang bật.
  - `borderHairline` (`rgba(255, 255, 255, 0.08)`): Đường viền mảnh `1px` phân tách bề mặt.
  - `textPrimary` (`#F5F5F7`) & `textSecondary` (`#8E8E93`): Cấp độ chữ chính và phụ (đảm bảo độ tương phản chuẩn WCAG AA `>= 4.5:1`).
  - `actionPrimaryBg` (`#F5F5F7`) & `actionPrimaryFg` (`#000000`): Nút hành động chính (`Display`) tương phản trắng trên đen sạch sẽ.
  - `accentSignal` (`#0A84FF`): Chỉ báo trạng thái kết nối đồng bộ hoặc thanh tiêu điểm.
- **Typography:** Sử dụng font hệ thống không chân (`SF Pro` trên iOS / `Inter` đóng gói kèm app để đồng nhất trên Android), bật `FontFeature.tabularFigures()` cho toàn bộ thông số số học (`120 Hz`, `15m`, `Cue 1/4`, `BPM`).
- **Accessibility & Motion:** Mọi vùng chạm đơn đạt tối thiểu `44x44 pt`; không bao giờ kẹp cứng `textScaleFactor`; khi hệ thống bật `MediaQuery.disableAnimationsOf(context)` (Reduced Motion), tắt hiệu ứng chớp strobe cường độ cao và chuyển cảnh tức thì.

---

## 3. Luồng Màn hình & Trải nghiệm Người dùng (UX Architecture)

### 3.1. Màn hình Chính — `StudioScreen` (Chiều dọc)
Từ trên xuống dưới chia làm 4 vùng rõ ràng, không cuộn lồng nhau phức tạp:
1. **Thanh đỉnh tối giản:** Nút `Presets` (mở ngăn Mẫu dựng sẵn & Bảng đã lưu), nút `Export` (xuất video MP4), và huy hiệu `PRO` (mở bảng nâng cấp nếu đang ở bản Free).
2. **Khung Live LED Preview (Tỷ lệ 16:9):** Chạy trực tiếp bộ Fragment Shader thật ở 60/120fps phản ánh đúng mọi thay đổi theo thời gian thực. Góc phải trên hiển thị nhãn thông số mảnh (`120 HZ · 15M`).
3. **Cụm Soạn thảo Tức thì & Thanh Tác vụ Nhanh (Quick Strip):**
   - Ô nhập văn bản đặt cạnh nút chính **`Display`** (chạm là xoay ngang phát toàn màn hình ngay).
   - Hàng nút gạt nhanh (Quick Pills):
     - `Distance`: Chuyển vòng `3m` → `15m` → `40m` (hoặc `Custom` khi người dùng tự kéo thanh trượt).
     - `Beat`: Bật/tắt chế độ bắt nhịp âm thanh qua mic.
     - `Mirror`: Bật/tắt chế độ lật gương ngang cho kính xe ô tô / gương quay phim.
4. **Ngăn Điều khiển 3 Phân đoạn (Segmented Control Card):**
   - **Tab 1 — `Surface` (Kiểu hiển thị & Chuyển động):**
     - Chọn 1 trong 4 bề mặt quang học: `RGB Matrix` (*Free*), `Split-Flap` (*Pro*), `Neon Tube` (*Pro*), `Dot Mask` (*Pro* — chọn hạt hình thoi, ngôi sao, trái tim).
     - Chọn bảng màu chữ (Đơn sắc độ sáng cao hoặc Gradient 2 điểm), màu nền, khung viền mảnh (Edge Frame), hướng chạy (`Left`, `Right`, `Up`, `Down`, `Static`), và thanh trượt tinh chỉnh tốc độ/mật độ hạt.
   - **Tab 2 — `Cue List` (Danh sách câu sân khấu):**
     - Thêm, sửa, kéo thả sắp xếp tối đa `20` câu hiển thị liên tiếp (ví dụ danh sách khẩu hiệu cổ vũ theo từng bài hát).
     - Chọn chế độ chuyển câu: bằng phím cứng **Âm lượng (+/-)**, **Lắc cổ tay**, hoặc **Tự động chuyển sau N chu kỳ cuộn**.
   - **Tab 3 — `Sync` (Ghép nhiều máy Crowd-Sync):**
     - Nút `Create Group (Host)` để tạo phiên ghép `2..8` máy kèm mã QR động + tín hiệu BLE, hoặc `Join Group` để quét tham gia và chọn thứ tự vị trí máy (`Slot 1..N`).

### 3.2. Màn hình Trình chiếu — `StagePlayerScreen` (Chiều ngang Toàn màn hình)
- **Tối ưu Phần cứng Tự động:** Khi mở màn hình, tự động khóa xoay ngang (`landscapeLeft`, `landscapeRight`), ẩn thanh trạng thái/điều hướng hệ thống (`SystemUiMode.immersiveSticky`), kích hoạt `WakeLock` giữ sáng liên tục và lưu mức độ sáng hiện tại rồi đẩy độ sáng màn hình lên `1.0` (100%).
- **Stage Touch-Lock (Khóa chống chạm nhầm):**
  - Sau `2000ms` kể từ lúc vào màn hình (hoặc từ lần thao tác cuối), toàn bộ nút điều khiển mờ dần về `0%` và chuyển sang trạng thái `TouchLockState.locked`.
  - Khi đang khóa, mọi cú chạm nhầm lúc cầm điện thoại giơ cao đều bị hấp thụ an toàn; chỉ hiện một viên thuốc mảnh mờ ở góc dưới `"Hold 1.5s to unlock"` kèm vòng tiến trình mảnh khi người dùng nhấn giữ. Giữ đủ `1500ms` mới mở khóa thanh điều khiển để thoát hoặc chỉnh nhanh.
- **Điều khiển Vật lý Không cần Nhìn:**
  - Ngay cả khi màn hình đang khóa cảm ứng, bấm **Volume Down** sẽ tiến sang câu kế tiếp trong `Cue List`, bấm **Volume Up** lùi về câu trước, hoặc **lắc cổ tay** vượt ngưỡng gia tốc tịnh tiến `14.0 m/s²` (thời gian hồi chống lặp `800ms`, khi bật tùy chọn Shake) để tiến câu kế tiếp, đi kèm một nhịp rung `HapticFeedback.mediumImpact()` xác nhận.

### 3.3. Các Ngăn Tiện ích (Clean iOS Bottom Sheets)
- **`PresetsSheet`:** Gồm 2 mục `Templates` (mẫu chuẩn cho *Airport Pickup*, *Concert Cheering*, *Car Courtesy Sign*, *Bar/Cafe Order*) và `Saved` (danh sách bảng người dùng đã lưu hoặc ghim).
- **`ExportSheet`:** Chọn độ phân giải (`720p 60fps` *Free* kèm chữ chìm đơn sắc `"LED Studio"` cỡ nhỏ độ mờ `40%` ở góc phải dưới, hoặc `1080p 60fps Clean` *Pro* hoàn toàn không nhãn), hiển thị thanh tiến trình xuất MP4 chính xác theo phần trăm kèm nút `Cancel`, xuất xong mở thẳng Share Sheet hệ thống.
- **`ProUnlockSheet`:** Hiển thị danh sách quyền lợi Pro rõ ràng, một nút mua **Lifetime Pro** (trả 1 lần sở hữu vĩnh viễn), nút **Restore Purchases**, và nút tùy chọn **Unlock 24h via Short Video** (chỉ xuất hiện khi quảng cáo thưởng đã tải sẵn sàng).

---

## 4. Kiến trúc Kỹ thuật & Thuật toán Đột phá

### 4.1. Tổ chức Thư mục & Ranh giới Phụ thuộc
Ứng dụng tổ chức theo mô hình **Feature-First Layered MVVM** trong một Flutter package duy nhất, sử dụng **Riverpod 3.x** cho quản lý trạng thái & Dependency Injection và **Drift (SQLite)** cho lưu trữ bền vững:

```text
lib/
  main.dart                  # Cài đặt crash logger & error handlers, gọi bootstrap()
  bootstrap.dart             # Khởi tạo Drift DB, khôi phục Theme & IAP trước khi nạp Ad SDK
  app.dart                   # MaterialApp.router với iOS Clean Dark Theme & GoRouter
  core/
    result/                  # sealed Result<T, F> và các lớp Failure định kiểu
    clock/                   # clockProvider (package:clock) phục vụ test tất định
  theme/
    tokens.dart              # Primitive & Semantic tokens (màu, khoảng cách, bo góc, thời lượng)
    studio_theme.dart        # ThemeExtension & ThemeData (không chứa raw color ngoài thư mục này)
  data/
    database/                # Drift AppDatabase, bảng STRICT, DAOs (ẩn hoàn toàn khỏi UI)
    repositories/            # PresetRepository, EntitlementRepository
  services/
    display/                 # DisplayHardwareGateway (brightness, wakelock, orientation)
    audio/                   # AudioBeatService (PCM RAM stream -> Biquad low-pass -> beatLevel)
    input/                   # HardwareInputGateway (volume button intercept, accelerometer shake)
    sync/                    # P2pSyncGateway (BLE GATT time ping-pong + Dynamic QR payload)
    export/                  # VideoExportService (offscreen shader render -> native MP4 encoder)
    monetization/            # MonetizationService (IAP Lifetime + Preloaded Rewarded Ad)
  routing/
    app_router.dart          # GoRouter ('/' StudioScreen, '/stage' StagePlayerScreen)
  features/
    led_engine/              # BannerConfig, SmartDistanceCalculator, GlyphMatrixRasterizer, OpticalLedPainter
    studio/                  # StudioScreen, StudioNotifier, widgets điều khiển
    stage_player/            # StagePlayerScreen, StagePlayerNotifier, TouchLockController
    crowd_sync/              # CrowdSyncSheet, CrowdSyncNotifier, ClockOffsetEstimator
    presets/                 # PresetsSheet, PresetsNotifier
    monetization/            # ProUnlockSheet, isProEntitledProvider
shaders/
  rgb_matrix.frag            # Bóng LED SMD tròn/vuông + tán xạ Gaussian sub-pixel bloom
  split_flap.frag            # Bảng lật cơ học sân bay có khe rãnh & hiệu ứng lật lá
  neon_tube.frag             # Ống đèn phát sáng lõi trắng + quầng hào quang màu
  shaped_dot.frag            # Mặt nạ SDF hình thoi, ngôi sao, trái tim sắc nét
```

**Quy tắc phụ thuộc một chiều:** `features/*` chỉ phụ thuộc xuống `services/`, `data/repositories/`, `theme/` và `core/` (riêng `studio`, `stage_player`, `crowd_sync` được phép import model/widget hiển thị của `features/led_engine`). Tuyệt đối không rò rỉ symbol của `package:drift` hay plugin phần cứng trực tiếp vào Widget.

### 4.2. Lõi Render 2-Pass Hybrid Optical Shader (120fps)
Để vừa đạt 120fps ổn định trên cả máy tầm trung, vừa hỗ trợ trọn vẹn dấu Tiếng Việt phức tạp (`ẫ`, `ệ`, `ử`) mà không cần tự chế font bitmap dễ lỗi:
1. **Pass 1 — `GlyphMatrixRasterizer` (Chạy khi đổi cấu hình chữ, được cache):**
   - Dùng `ui.ParagraphBuilder` dựng chuỗi văn bản ở chiều cao điểm ảnh đúng bằng số hàng ma trận mục tiêu `matrixRows` (từ `12` đến `48` px).
   - Xuất ra đối tượng `ui.Image` thu nhỏ lưu trong bộ nhớ GPU. Khi chữ chỉ đang cuộn hoặc nháy theo nhạc, Pass 1 **không chạy lại** (0% tải CPU dựng chữ mỗi frame).
2. **Pass 2 — `OpticalLedPainter` + GLSL Fragment Shaders (Chạy mỗi nhịp `Ticker` trên GPU Impeller):**
   - Truyền `ui.Image` từ Pass 1 làm `sampler2D uGlyphTex` cùng các biến `uniform`: `uResolution` (`vec2`), `uMatrixRows` (`float`), `uScrollOffset` (`vec2` hỗ trợ cuộn ngang/dọc/tĩnh), `uBeatLevel (0.0..1.0)`, `uMirrorX (0.0 | 1.0)`, `uPrimaryColor`, `uSecondaryColor`, `uBgColor`, `uFlapProgress`.
   - Shader chia khung hình thành lưới ô vuông kích thước `cellSize = uResolution.y / uMatrixRows`, lấy mẫu màu tại tâm ô từ `uGlyphTex` (có lật trục ngang `uv.x = 1.0 - uv.x` khi `uMirrorX == 1.0`), vẽ hình dáng hạt LED bằng hàm khoảng cách có dấu (SDF) và cộng quầng sáng bloom nhân với hệ số `1.0 + 0.45 * uBeatLevel`.

### 4.3. Thuật toán `SmartDistanceCalculator`
Hàm thuần túy không trạng thái ánh xạ mức khoảng cách sang tham số vật lý của bảng LED:

| Mức khoảng cách | Bối cảnh điển hình | Số hàng ma trận (`matrixRows`) | Vận tốc cuộn cơ sở (`dp/s`) | Quy tắc tương phản |
| :--- | :--- | :---: | :---: | :--- |
| **3m (`Near`)** | Quầy bar, họp nhóm, bàn làm việc | `32` | `140` | Cho phép nền màu tối nhẹ |
| **15m (`Medium`)** | Sảnh đón sân bay, vỉa hè, cửa hàng | `20` | `220` | Tương phản cao (`>= 7:1`) |
| **40m+ (`Far`)** | Khán đài sân vận động, sân khấu lớn | `12` | `300` | Khóa nền `#000000`, nét chữ đậm `w800` |

### 4.4. Thuật toán `AudioBeatService` (Zero-Storage RAM Pipeline)
- Thu luồng âm thanh mono `16000 Hz`, kích thước khối `512 mẫu` (~32ms). Không bao giờ ghi xuống bộ nhớ lưu trữ hay truyền qua mạng.
- Cho khối mẫu đi qua bộ lọc thông thấp bậc hai (`Biquad Low-Pass`, tần số cắt `f_c = 150 Hz`, `Q = 0.707`) để cô lập dải trống trầm (kick/bass) và loại bỏ tiếng hú giọng người xung quanh.
- Tính năng lượng bình phương trung bình $E_k = \frac{1}{N}\sum x_i^2$ của khung thứ $k$, so sánh với trung bình trượt $\bar{E}$ của `40` khung gần nhất:
  - Nếu $E_k > 1.35 \cdot \bar{E}$ và đã qua thời gian trơ tối thiểu `180ms` kể từ đỉnh nhịp trước (chống nháy kép): đặt `beatLevel = 1.0`.
  - Ở các frame render giữa hai đỉnh nhịp: `beatLevel = beatLevel * 0.86` tạo hiệu ứng bùng sáng nhanh và tắt mượt như đèn sân khấu thật.

### 4.5. Giao thức Đồng bộ Nhiều Máy Offline (`Crowd-Sync`)
Hỗ trợ ghép từ `2` đến `8` điện thoại đặt cạnh nhau chạy chữ nối tiếp không cần Internet:
1. **Khớp Độ lệch Đồng hồ (`ClockOffsetEstimator`):**
   - Mỗi máy duy trì một đồng hồ đơn điệu nội bộ `localMonoMs` (từ `Stopwatch` khởi chạy cùng ứng dụng, không bị ảnh hưởng khi hệ điều hành tự chỉnh giờ hệ thống).
   - **Kênh chính (BLE Local):** Máy Host phát BLE Advertising kèm mã phòng 4 ký tự; các máy Joiner kết nối GATT, thực hiện 5 lượt gói tin `(t1, t2, t3, t4)`, loại bỏ 2 mẫu có độ trễ khứ hồi (`RTT`) cao nhất và lấy trung bình 3 mẫu còn lại:
     $$\Delta_{\text{offset}} = \frac{(t_2 - t_1) + (t_3 - t_4)}{2}$$
   - **Kênh dự phòng quang học (Optical Dynamic QR):** Màn hình Host đồng thời hiển thị một mã QR cập nhật ở `15 fps` chứa chuỗi JSON nén `{cfg, slots, t0, hostNow}`. Khi Bluetooth bị tắt hoặc nhiễu nặng tại sân vận động, máy Joiner chỉ cần hướng Camera quét 3 khung QR liên tiếp, tính $\Delta_{\text{offset}} = \text{median}(\text{hostNow}_i - \text{localMono}_i + 45\text{ms})$ (bù độ trễ pipeline camera cố định `45ms`), chọn vị trí máy `slotIndex` (`0` tới `N - 1`) là hoàn tất ghép nối.
2. **Tính Tọa độ Cuộn Chuẩn hóa theo Chiều cao:**
   Để hai điện thoại có kích thước màn hình khác nhau (ví dụ `6.1 inch` và `6.7 inch`) đặt cạnh nhau không bị lệch dòng chữ, tọa độ cuộn được tính theo đơn vị **chiều cao bảng LED chuẩn hóa** ($H = 1.0$, chiều rộng chuẩn hóa của máy thứ $k$ là $A_k = W_k / H_k$, với mặc định chuẩn $A_{\text{std}} = 16/9$ hoặc chiều rộng tích lũy của các máy đứng trước):
   $$u_{\text{local}}(t) = \bigl((t_{\text{mono}} + \Delta_{\text{offset}} - t_0) \cdot v_{\text{norm}} \bmod L_{\text{cycle}}\bigr) - \text{slotIndex} \cdot A_{\text{slot}}$$
   Sau khi chốt $\Delta_{\text{offset}}$ và `t0`, tất cả các máy tự render hoàn toàn độc lập với độ lệch dưới `25ms` suốt thời gian trình chiếu mà không cần duy trì kết nối mạng.

---

## 5. Mô hình Dữ liệu (Drift SQLite) & Quy tắc Thương mại hóa

### 5.1. Lược đồ Cơ sở dữ liệu (`STRICT` Tables)
- Bảng **`saved_banners`**:
  - `id` (`TEXT PRIMARY KEY` — UUID v4)
  - `title` (`TEXT NOT NULL`)
  - `payload_json` (`TEXT NOT NULL` — chứa `schemaVersion: 1`, `BannerConfig`, và danh sách `CueItem`)
  - `is_pinned` (`INTEGER NOT NULL DEFAULT 0` — `CHECK (is_pinned IN (0, 1))`)
  - `updated_at_utc_ms` (`INTEGER NOT NULL`)
- Bảng **`entitlement_cache`**:
  - `singleton_id` (`INTEGER PRIMARY KEY CHECK (singleton_id = 1)`)
  - `is_lifetime_pro` (`INTEGER NOT NULL DEFAULT 0`)
  - `rewarded_expires_at_utc_ms` (`INTEGER NOT NULL DEFAULT 0`)
  - `updated_at_utc_ms` (`INTEGER NOT NULL`)

### 5.2. Phân tầng Quyền lợi Freemium & Khởi tạo Không Làm Phiền
- **Miễn phí vĩnh viễn (Free Tier):** Bề mặt `RGB Matrix`, tự căn khoảng cách `3m / 15m / 40m`, `Stage Touch-Lock`, `Cue List` tối đa 3 câu với điều khiển nút Âm lượng/Lắc tay, `Mirror HUD` kính xe, lưu 5 bảng hiệu, xuất video `720p`.
- **Mở khóa Pro (Lifetime IAP hoặc 24h qua 1 Rewarded Video):** Các bề mặt `Split-Flap`, `Neon Tube`, `Dot Mask` (Trái tim/Ngôi sao/Hình thoi), `Audio Beat-Reactive` qua mic, `Crowd-Sync` ghép nhiều máy, `Cue List` không giới hạn (tới 20 câu), lưu không giới hạn và xuất video `1080p 60fps` sạch không nhãn.
- **Quy tắc Bảo vệ Người dùng Trả phí (`bootstrap.dart`):**
  1. Đọc `entitlement_cache` và đối chiếu giao dịch IAP (`restorePurchases` ngầm) **trước tiên**.
  2. Nếu `isLifetimePro == true`, **không khởi tạo SDK quảng cáo**, không nạp bất kỳ tài nguyên quảng cáo nào và không hiển thị hộp thoại xin quyền theo dõi quảng cáo.
  3. Đối với người dùng Free, chỉ nạp sẵn (`preload`) 1 quảng cáo thưởng ở chế độ nền sau khi khung hình đầu tiên đã vẽ xong (`addPostFrameCallback`); nút *"Unlock 24h via Short Video"* chỉ hiển thị khi quảng cáo đã sẵn sàng.

---

## 6. Xử lý Lỗi Biên, Vòng đời Phần cứng & Chiến lược Kiểm thử

### 6.1. Ma trận Xử lý Tình huống Biên (`sealed Failure`)
| Tình huống | Mã `Failure` | Hành vi khôi phục an toàn (Graceful Degradation) |
| :--- | :--- | :--- |
| Từ chối quyền Microphone | `MicPermissionDenied` | Tự động chuyển nút `Beat` sang chế độ **Tap-Tempo / Auto-BPM (120 BPM)**, hiển thị banner mảnh không chặn màn hình kèm nút mở Cài đặt nếu muốn dùng Mic. |
| Bluetooth tắt / Từ chối quyền BLE | `BleUnavailable` | Trong `CrowdSyncSheet`, tự động chuyển sang chế độ **Optical Dynamic QR** để ghép máy hoàn toàn bằng Camera và màn hình. |
| Từ chối quyền Camera khi Join QR | `CameraPermissionDenied` | Cho phép nhập mã phòng 4 ký tự qua BLE (nếu BLE bật) hoặc hiển thị hướng dẫn cấp quyền Camera rõ ràng. |
| Ứng dụng bị đẩy xuống nền / Khóa máy | Lifecycle `inactive/paused` | `StageLifecycleGuard` lập tức trả lại độ sáng gốc của máy, giải phóng `WakeLock`, dừng luồng thu PCM Mic và dừng quảng bá BLE. |
| Thiếu dung lượng khi xuất MP4 | `ExportStorageInsufficient` | Dừng bộ mã hóa ngay lập tức, xóa file `.mp4.part` tạm và thông báo dung lượng cần thiết từ mã lỗi định kiểu. |

### 6.2. Chiến lược Kiểm thử Bắt buộc (4 Cổng Chất lượng)
1. **Unit Tests Thuần Dart (`test/unit/`):**
   - Kiểm chứng bảng đầu ra `SmartDistanceCalculator` trên mọi kích thước khung hình.
   - Kiểm chứng `ClockOffsetEstimator` và công thức tọa độ cuộn `CrowdSync` với `FakeClock`: hai máy lệch đồng hồ bất kỳ phải tính ra vị trí chữ khớp nhau với sai số `< 1 pixel`.
   - Kiểm chứng bộ lọc thông thấp Biquad và phát hiện đỉnh nhịp `BeatDetector` bằng mảng sóng sin tổng hợp `80 Hz` (kích nhịp) so với nhiễu giọng nói `1000 Hz` (không kích nhầm).
   - Kiểm chứng máy trạng thái `TouchLockController` (tự khóa sau `2000ms`, hủy mở khóa nếu thả tay ở `1400ms`, mở khóa đúng ở `1500ms`).
2. **Data & Repository Tests (`test/data/`):**
   - Kiểm thử `PresetRepository` và `EntitlementRepository` trên cơ sở dữ liệu Drift `NativeDatabase.memory()` thật (ràng buộc `STRICT`, ghim/bỏ ghim, hết hạn 24h của Rewarded Pro theo `Clock` giả lập).
3. **Widget, Accessibility & Layout Fit Tests (`test/widget/`):**
   - Kiểm thử `StudioScreen` và `StagePlayerScreen` trên ma trận màn hình nhỏ (`320x568`), chuẩn (`390x844`), lớn (`430x932`) và máy tính bảng ở mức phóng chữ `1.0x` tới `2.0x` đảm bảo **không có lỗi tràn viền (`RenderFlex overflow`)**.
   - Kiểm thử quy tắc thương mại hóa: khi `isLifetimePro == true`, xác nhận `AdGateway.initialize()` không bao giờ được gọi; khi `RewardedAd` chưa nạp xong, nút xem video không hiển thị.
   - Kiểm thử tỷ lệ tương phản màu token của giao diện iOS Clean Dark Studio và cây `Semantics` cho trình đọc màn hình.
4. **Shader & Golden Verification (`test/goldens/`):**
   - Biên dịch và chụp kiểm chứng 4 Fragment Shaders (`rgb_matrix`, `split_flap`, `neon_tube`, `shaped_dot`) ở trạng thái tĩnh và lật gương (`uMirrorX = 1.0`) để phát hiện sớm lỗi cú pháp GLSL hoặc sai lệch tọa độ UV.

---

## 7. Phân chia Lộ trình Triển khai (Implementation Milestones)

Để đảm bảo phạm vi mạch lạc và kiểm chứng chạy thật được ngay từ sớm, kế hoạch triển khai sẽ chia làm 3 chặng nối tiếp nhau trên cùng kiến trúc:
1. **Chặng 1 — Lõi Hiển thị & Trải nghiệm Sân khấu:** Dựng khung ứng dụng, hệ thống token **iOS Clean Dark Studio**, bộ 4 Fragment Shaders 2-Pass 120fps, `StudioScreen`, `SmartDistanceCalculator`, `Mirror HUD`, và `StagePlayerScreen` kèm `Touch-Lock` + `Cue List` (nút Âm lượng/Lắc tay).
2. **Chặng 2 — Tương tác Âm thanh & Đồng bộ Đám đông:** Hoàn thiện `AudioBeatService` (Biquad FFT/Low-pass RAM + Tap-Tempo fallback) và `Crowd-Sync` (BLE GATT Time Ping-Pong + Optical Dynamic QR Sync).
3. **Chặng 3 — Lưu trữ, Xuất Video & Thương mại hóa:** Hoàn thiện Drift `PresetsSheet` (mẫu dựng sẵn & lưu trữ), `VideoExportService` (`720p/1080p 60fps` MP4 phần cứng) và `ProUnlockSheet` (Lifetime IAP + Preloaded 24h Rewarded Ad).
