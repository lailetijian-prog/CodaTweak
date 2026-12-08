# CodaTweak — Safari-style bottom bar as an injectable dylib for official Coda

Target: official Coda **0.1.6-beta1 (build 15)**, bundle `wow.caicai.coda`,
minimum iOS 16.0. No jailbreak: the dylib is injected into the IPA at
build time and the whole bundle is re-signed on install (AltStore/SideStore).

## Status (2026-12-09, stage 2 — source + tooling ready, not yet built)

- [x] Analysis (`ANALYSIS.md`) — feasible with conditions.
- [x] **Address verification (independent)** — all PlayerService addresses
      re-derived from the Mach-O symtab with a local parser and confirmed
      by disassembly. One correction to the analysis (see below).
- [x] dylib source (`src/CodaTweak.m`, pure ObjC + C).
- [x] GitHub Actions workflow (`.github/workflows/build.yml`, macos-15).
- [x] Settings.bundle (system Settings → Coda → 底栏样式, 3 options).
- [x] Injection script (`inject/inject.py`, LIEF-based, runs on Linux).
- [x] Injection pipeline dry-run validated (dummy dylib, full re-zip + verify).
- [ ] Repo creation — **awaiting name confirmation** (proposed: `CodaTweak`).
- [ ] CI build of the real dylib (macos-15).
- [ ] Real injection + IPA delivery.
- [ ] On-device verification (see checklist in ANALYSIS.md §5).

## Critical correction to ANALYSIS.md §2.3 (found by disassembly)

The analysis lists `PlayerService.shared` accessor as
`…6shared_Wz` at `0x100e1e558` and says to "call it" to get the singleton.
**That is wrong and would crash.** Disassembly + segment layout show:

- `0x100e1e558` (`…6shared_Wz`) is in `__DATA,__data` — it is the
  `swift_once` TOKEN (data), not a function. Calling it = jumping into data.
- `0x1004b3bf4` (`…6shared_WZ`, `__TEXT`) is the initializer function: it
  allocates the PlayerService and stores it to `0x100ea6850`.
- `0x100ea6850` (`…6sharedACvpZ`, `__DATA,__common`) is the global storage
  holding the singleton pointer.

The dylib therefore **reads** the instance pointer from `0x100ea6850 + slide`
and nil-checks it (the app initialises PlayerService at launch, so it is
set by the time the dylib runs). It never calls the `_Wz` token.

Verified method addresses (all in `__TEXT`, real functions, MainActor
isolation check in the prologue — call on the main thread only):

| Method | VM address |
|---|---|
| PlayerService instance storage (`ACvpZ`) | `0x100ea6850` |
| `togglePlayPause()` | `0x1004b156c` |
| `previous()` | `0x1004b1fa0` |
| `advanceToNext(userInitiated:)` (pass `true`) | `0x1004c271c` |

All addresses are valid ONLY for build 15. The dylib refuses to activate
unless `CFBundleIdentifier == wow.caicai.coda` and `CFBundleVersion == "15"`.

## How it works

- Constructor only registers observers (no UI work at load).
- After the app is active and the key window exists, the dylib finds the
  `UITabBarController` (recursive `children` traversal, same as the fork's
  `NativeTabBarVisibility.tabBarController(in:)`).
- Style comes from UserDefaults key `settings.bottomBarStyle`
  (`original` / `scrollCollapse` / `safari`, default `safari`), live via
  `NSUserDefaultsDidChangeNotification`.
- **safari**: hides the native tab bar (`setTabBarHidden:animated:`, iOS 26
  API invoked at runtime via `objc_msgSend` so the dylib builds against an
  older SDK), moves the mini-player accessory off-screen with a transform
  (frosted mask fallback if it cannot be located), overlays a UIKit
  frosted-glass capsule (左推荐 / 中间迷你播放窗 / 右音乐库). Swipe up on
  the middle → haptic (medium) → 探索 (`selectedIndex = 1`); swipe left →
  next track, swipe right → previous; tap left/right → 推荐/音乐库.
  Playback uses the direct-address PlayerService calls above (main thread);
  fallback is `accessibilityActivate()` on the mini-player buttons.
  Track title/cover/playing state are read from `MPNowPlayingInfoCenter`.
- **original**: restores the stock bar (does nothing else).
- **scrollCollapse**: v1 behaves like original (not yet implemented).
- Tapping the middle title to open Now Playing is NOT in v1.
- The capsule hides while a modal (e.g. Now Playing) is presented.

## Build (GitHub Actions, macos-15)

The dylib uses only stable system APIs, so it does not need the iOS 26 SDK
and does not wait for a macos-26 runner. The workflow compiles one file
(`src/CodaTweak.m`) with `xcrun -sdk iphoneos clang` (arm64, min iOS 16.0)
and uploads `CodaTweak.dylib` as an artifact. See `.github/workflows/build.yml`.

## Inject (Linux, LIEF)

`insert_dylib` / `optool` do the same job (add one `LC_LOAD_DYLIB`) but are
macOS binaries; this VM is Linux, so the injector uses LIEF, which was
validated on the official binary: it adds
`@executable_path/Frameworks/CodaTweak.dylib`, keeps the existing rpath,
and preserves the full 290,262-symbol symtab and all PlayerService addresses.

```
python3 inject/inject.py <official-ipa> <CodaTweak.dylib> <output-ipa>
```

Output is an UNSIGNED IPA (the original is unsigned too). Install with
AltStore/SideStore, which re-sign the whole bundle with the user's Apple ID.

The official IPA is only read locally and is never uploaded anywhere.

## Install (for the user)

1. Install the injected IPA with AltStore or SideStore (own Apple ID).
2. System Settings → Coda → 底栏样式：原始版本 / 滚动收缩 / Safari 风格
   (default Safari 风格). Changing it switches live (no reinstall).
3. Test: app launches without crashing; Safari capsule appears; left/right
   buttons switch tabs; swipe up on the middle enters 探索 with haptic;
   left/right swipe changes track; play/pause works; all three styles;
   Now Playing sheet hides the capsule.

## Known risks (need on-device verification)

- Mini-player accessory view location is heuristic (position/size); if it
  cannot be found the frosted mask is used instead — verify the original
  mini player is actually covered.
- Direct-address PlayerService calls are build-15-only (version-gated) and
  must run on the main thread; the accessibility fallback is best-effort.
- The dylib only activates where the official app uses a UITabBarController
  (iOS 26 path). On iOS 16–25 the official app uses its legacy custom bar,
  so the dylib stays inert there.
- Scroll-collapse style is not implemented in v1 (behaves like original).
- Tap on the middle title to open Now Playing is not in v1.
