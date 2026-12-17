# LED Banner Pro Studio (Phase 3: Drift SQLite Presets, Hardware MP4 Export & Freemium Lifetime Pro) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver Phase 3 on top of the merged Phase 1 + Phase 2 foundation: Drift SQLite persistence (`saved_banners` and `entitlement_cache` `STRICT` tables), built-in scenario templates, hardware MP4 video export (`720p` Free with subtle monochrome watermark, `1080p 60fps` clean Pro), and clean Freemium Lifetime Pro + Preloaded 24h Rewarded Ad monetization where paying Pro users never initialize the Ad SDK.

**Architecture:** Confine `package:drift` and `package:sqlite3` strictly inside `lib/data/` behind immutable value models and single-write-path `db.transaction` repositories (`PresetRepository`, `EntitlementRepository`). Wrap IAP, Rewarded Ads, and offscreen MP4 encoding/sharing behind `abstract interface class` gateways in `lib/services/`. Derive a single `isProEntitledProvider` checking Lifetime Pro or `Clock`-verified 24h Rewarded expiry, and surface `PresetsSheet`, `ExportSheet`, and `ProUnlockSheet` in the iOS Clean Dark Studio aesthetic (zero UI emojis, 44px touch targets, `EdgeInsetsDirectional` only).

**Tech Stack:** Flutter 3.24.4 / Dart 3.5.4, `drift: ^2.20.0`, `drift_dev: ^2.20.0`, `build_runner: ^2.4.12`, `sqlite3_flutter_libs: ^0.5.24`, `sqlite3: ^2.4.6`, `path_provider: ^2.1.4`, `path: ^1.9.0`, `uuid: ^4.5.1`, `flutter_riverpod: ^2.6.1`, `clock: ^1.1.1`.

---

## Tasks
1. **Task 1:** Add Drift/SQLite/UUID dependencies, `build.yaml` (`generate_for` fenced to `lib/data/database/**`), Phase 3 zero-emoji EN/VI ARB strings, `AppDatabase` (`STRICT` tables + `beforeOpen` pragmas + `BannerDao` + `EntitlementDao`), `build_runner` codegen, and `test/data/app_database_test.dart` on `NativeDatabase.memory()`.
2. **Task 2:** Immutable `SavedBanner` (`schemaVersion: 1` codec) and `EntitlementRecord`, `PresetRepository` (single write path + 4 built-in templates), `EntitlementRepository`, and `test/data/repositories_test.dart`.
3. **Task 3:** `IapGateway`, `AdGateway` (sealed `RewardedAdOutcome`: `RewardedGranted` / `RewardedDismissed` / `RewardedNoFill`), `EntitlementNotifier` (restores IAP *before* Ad SDK init; `isLifetimePro` never calls `adGateway.initialize()`), derived `isProEntitledProvider`, and `test/unit/monetization/entitlement_notifier_test.dart`.
4. **Task 4:** `VideoExportGateway` (`com.ledstudio.app/video_export`), `VideoExportNotifier` (fixed `dt = 1/60s` offscreen `OpticalLedPainter` RGBA loop, 720p Free subtle watermark vs 1080p clean Pro, atomic finish & `.mp4.part` cleanup on cancel/insufficient storage), and `test/unit/export/video_export_notifier_test.dart`.
5. **Task 5:** Clean iOS sheets `PresetsSheet`, `ExportSheet`, `ProUnlockSheet` (Rewarded button shown ONLY when `isRewardedAdLoaded == true`), Pro feature gating in `StudioScreen` / `StudioControlCard` / `StudioQuickStrip`, and `bootstrap.dart` composition wiring (post-frame ad preload for non-Pro only).
6. **Task 6:** `test/widget/studio/phase3_presets_export_monetization_test.dart` (real `NativeDatabase.memory()`, Ad button hiding, Lifetime zero-Ad-init, export progress/cancel, responsive fit `320x568..430x932`), full verification gate, final branch review, and merge into `main`.
