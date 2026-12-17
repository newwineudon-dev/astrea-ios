# ASTRÉA for iPhone and iPad

A native SwiftUI version of [ASTRÉA](https://astrea-sky.pages.dev): today's Moon (or any day's), the sky map,
a Moon-phase calendar, and a camera mode that lays the star map over the real sky. Thai interface.

- Everything is calculated on the device; the app makes no network requests.
- iOS 16 or later. Same astronomy as the web version (unit tests check the numbers match).

## Build

The project file is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open Astrea.xcodeproj
```

Choose your team under Signing & Capabilities, then run on your iPhone.

GitHub Actions builds every push on macOS, runs the tests, takes simulator screenshots, and produces an
**unsigned** `Astrea-unsigned.ipa`. To install that on a phone it must be signed (e.g. with a free Apple ID in
Sideloadly or AltStore, or with your developer account).

## Credits

Moon photo: Gregory H. Revera (CC BY-SA 3.0). Planet and star photos: see the app's About tab.
City data: GeoNames (CC BY 4.0). Fonts: IBM Plex Sans Thai and Trirong (SIL OFL 1.1, see `Astrea/Resources/OFL-fonts.txt`).
