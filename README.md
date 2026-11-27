# Cinejoy - Liquid Glass iOS app (iOS 26+, Xcode 26)

A native SwiftUI shell around the site: floating Liquid Glass tab bar, native Search tab,
glass back/share buttons, splash screen, pull-to-refresh, haptics, and a locked viewport
(no pinch or double-tap zoom), and a custom video player UI that replaces the site's own controls
(`PlayerScript.swift`, switch it off with `AppConfig.customPlayer = false`).

## Build on GitHub (no Mac needed)
1. Create a GitHub repo and upload everything in this folder (including the hidden `.github` folder).
2. Open the Actions tab -> "Build IPA" (press Run workflow if it doesn't start).
3. Download the `Cinejoy-ipa` artifact, unzip it, and sign/install `Cinejoy.ipa` with Sideloadly, AltStore or SideStore.

## Build on a Mac
    brew install xcodegen && xcodegen && open Cinejoy.xcodeproj
Set your Team and bundle ID.

## Customize
Edit `Cinejoy/AppConfig.swift`: tabs (paths on the site), search URL (`searchPath`),
hidden elements (`hideSelectors`), accent colour, allowed domains.
