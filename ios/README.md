# Meal Vision iOS

This folder contains the native iOS frontend for Meal Vision, built with SwiftUI.

## Design direction

The UI is influenced by modern wellness apps and the references you shared:

- bold summary cards
- warm orange and green accents
- soft layered backgrounds
- nutrition metrics with strong visual hierarchy
- meal-photo-first capture flow

## Requirements

- Xcode 15 or later
- iOS 17 or later target
- The FastAPI backend running locally or on a reachable network host

## Backend URL

The app defaults to `http://127.0.0.1:8000`.

- For iOS Simulator on the same Mac, `127.0.0.1` is usually fine.
- For a physical iPhone, update the server URL in the Profile tab to your Mac's LAN IP, such as `http://192.168.1.20:8000`.

## Project setup

This repository includes a `project.yml` for XcodeGen.

1. Install Xcode.
2. Install XcodeGen if needed.
3. Generate the project.
4. Open the generated Xcode project and run it.

```bash
brew install xcodegen
cd ios
xcodegen generate
open MealVisionIOS.xcodeproj
```

If you prefer, you can also create a new SwiftUI iOS app in Xcode and copy the files from `MealVisionIOS/`.

## What the iOS app includes

- Dashboard with daily calories, macros, streaks, and logged meals
- Native meal capture with `PhotosPicker`
- Upload meal image to backend for LLM meal analysis
- Recommendations for evening and next-morning meals
- Editable profile and backend server URL

## Notes

- The current local environment only has Apple Command Line Tools, not full Xcode, so the iOS app files were authored but not built in this shell.
- The backend already supports the API contract used by this app.
