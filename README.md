# Domino Counter

A Flutter scoreboard app for domino games with on-device YOLOv8 camera scanning to count domino dots automatically.

## Features

- **Camera Domino Scanner:** Take a photo of dominos aligned in the guide box to detect and sum pip counts offline using an on-device YOLOv8 TFLite model.
- **2, 3, or 4 Players / Teams:** Switch between 2 stacked cards, a 2+1 layout for 3, or a 2×2 grid for 4. Tap any name to edit it.
- **Quick Add / Subtract Sheet:** Toggle between `+ Add` and `- Subtract`, use cumulative presets (`5, 10, 15, 20, 25, 50`), or type a custom number with a live score preview.
- **Target Win Score:** Choose a preset (`Off`, `100`, `101`, `151`, `200`) or set a custom target score to trigger a winner alert.
- **Score History & Undo:** View timestamped round entries in the history sheet and undo the last change from either the top bar or history view.
- **Auto-Save:** Saves scores, player names, player count, target score, and history locally via `shared_preferences` so games survive app restarts.
- **In-App Updates (Android):** Checks GitHub Releases automatically on launch (and on demand in Game Settings), downloads the ABI-matched APK, and opens the Android installer.

## Download (Android)

Download the latest APK from [GitHub Releases](https://github.com/Ahmed-Khoukh/domino_counter/releases/latest):

- **`app-arm64-v8a-release.apk`** — most modern Android phones (2018+) *(recommended)*
- **`app-armeabi-v7a-release.apk`** — older 32-bit Android phones
- **`app-x86_64-release.apk`** — Android emulators and Intel tablets

### Install steps
1. Download the matching `.apk` file on your Android phone.
2. Tap the downloaded file and allow **Install unknown apps** when prompted.
*(If Android says "App not installed", try the other phone APK above.)*

## How Scanning Works

1. Tap **Scan Score** on a player or team card (requests camera permission only when scanning).
2. Align the dominos in a row inside the green rectangle guide and tap the shutter button.
3. The image is cropped to the guide box, square-padded in a background isolate, and passed to the on-device YOLOv8 model (`d-0` to `d-6` classes).
4. Review the detected boxes and tap **Confirm** to add the total, **Retake** to rescan, or **Cancel** to stay on the result screen.

## Project Structure

```text
lib/
├── main.dart                  # Loads saved state and launches ScoreboardScreen
├── scoreboard_screen.dart     # 2–4 player grid, Add/Subtract sheet, settings, and history UI
├── game_state.dart            # Pure game state, undo/win logic, and JSON serialization
├── camera_screen.dart         # Camera preview, lifecycle handling, and photo capture
├── bounding_box_overlay.dart  # Semi-transparent cutout guide for aligning dominos
├── detection_screen.dart      # Image cropping, shared YOLOv8 inference, and dot summation
├── app_update_service.dart    # Zero-dependency GitHub Releases updater service
└── app_update_dialog.dart     # In-app update prompt and download progress dialog

assets/models/
├── best_float32.tflite        # Active model bundled in app builds
├── best_float16.tflite        # Kept in repo for reference (not bundled in pubspec.yaml)
└── labels.txt                 # Class labels (d-0 through d-6)
```

## Run & Build Locally

Prerequisites: Flutter SDK (Dart `^3.10.4`), Android SDK (API 24+ / `minSdk = 24`).

```bash
flutter pub get
flutter run
flutter test
flutter build apk --release --split-per-abi
```

Release builds automatically sign with your keystore when `android/key.properties` is present (gitignored) and fall back to debug signing otherwise.
