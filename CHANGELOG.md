# Changelog

## 1.3.0
- Renamed (first MotoScreen, now ZScreen). The bundle id stays `com.motolink.app`, so it installs over older versions
  and keeps its settings. The release file is now `ZScreen.ipa`.
- New icon: TFT dash with a glowing tach arc and 7-segment speed.
- The app font follows the chosen font style (rounded by default) on iOS 16.1+.
- Settings redesigned with icons; Help screen with fixes for common problems; live hints under the
  connection status; step-by-step Mirror instructions; logo in the home screen toolbar.

## 1.2.0
- QR scanner rebuilt for bright TFT screens: starts slightly darker, adjustable camera brightness,
  zoom, tap to focus, close-up focus, torch, scan from a photo or screenshot, paste the link by hand.
- New app icon: a motorcycle TFT dash with a 7-segment speed readout (`design/make_icon.py`).
- Smoother UI: dashboard preview rendered off the main thread and only after changes settle,
  animated status, number transitions, button and screen transitions, haptics on connect / error.
- Mirror uses less battery: frames are dropped before scaling instead of after.
- Clear message when iOS blocks Local Network access.
- Fixes: brightness is restored if the app leaves the foreground while dimmed; GPS stops when
  leaving the Mirror tab without starting a broadcast.

## 1.1.0
- Light, dark and system app theme; Thai and English, switchable in the app.
- Dashboard designer: colour presets and per-colour pickers, three layouts, four font styles,
  km/h or mph, 12/24-hour clock, choose which fields show, speed alert, background photo,
  bottom margin for the bike's own status strip. Live preview.
- New app icon (SVG source in `design/`).
- Mirror: when the phone locks and iOS ends the broadcast, the bike switches to the dashboard.
- Security: listening ports only accept the dash that answered the probe; socket count capped;
  Wi-Fi password never written to the log and expires from the clipboard after 2 minutes.
- Port conflicts now show an error instead of waiting forever.
- Background work trimmed: stats and preview pause when the app is not visible.

## 1.0.0
- Dashboard over EasyConn/Carbit, screen-off software encoder, Mirror broadcast extension,
  in-app demo dash, onboarding and permissions.
