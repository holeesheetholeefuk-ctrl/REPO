# Cinejoy - Liquid Glass iOS app (iOS 26+, Xcode 26)

## Build on GitHub (no Mac needed)
1. Create a GitHub repo and upload everything in this folder (including the hidden `.github` folder).
2. Open the Actions tab -> "Build IPA" (press Run workflow if it doesn't start).
3. Download the `Cinejoy-ipa` artifact, unzip it, and sign/install `Cinejoy.ipa` with Sideloadly, AltStore or SideStore.

## Build on a Mac
    brew install xcodegen && xcodegen && open Cinejoy.xcodeproj
Set your Team and bundle ID, then add Capability: Background Modes -> Audio, AirPlay, and Picture in Picture.

## Customize
Edit `Cinejoy/AppConfig.swift`: tabs (paths on the site), hidden elements (`hideSelectors`), accent colour, allowed domains.
