# AGENTS.md

Instructions for humans and coding agents working on LegacyPad Display.

## Project goal

Keep a first-generation iPad Air useful as a real wired extended display for a
Mac. The tested device is an iPad Air (1st generation), Wi-Fi model A1474,
Apple part number MD785LL/B, running iOS 12.5.8.

## Product invariants

- The iPad client must remain compatible with iOS 12.0 or newer.
- The connection is cable-only through `usbmuxd`; do not silently introduce a
  Wi-Fi, cloud, browser, account, or telemetry dependency.
- The Mac must create a genuine extended display. Mirroring or recording the
  main display is not an equivalent implementation.
- The Mac host is a menu-bar-only `LSUIElement` app and must not create windows.
- Touch and audio forwarding are outside the current scope.
- Preserve the current working profile unless intentionally changing it:
  selectable 1024×768 native Retina and 1366×1024 More Space modes,
  2048×1536 video, 30 FPS, H.264 at 18 Mbps, and visible cursor.
- The iPad must remain on stock iOS. Never require a jailbreak, firmware
  replacement, SIP disabling, or persistent system modification.

## Repository structure

- `project.yml` — XcodeGen source of truth.
- `MacHost/` — menu-bar host, virtual display, ScreenCaptureKit, VideoToolbox,
  and native usbmuxd connection.
- `iPadClient/` — native UIKit iOS 12 receiver and H.264 renderer.
- `Shared/` — binary frame protocol shared by both targets.
- `Tools/` — small diagnostics used during development.
- `Assets/` — editable project artwork source.

The checked-in `iPadDisplay.xcodeproj` is generated. After build-setting or
source-list changes, run:

```sh
xcodegen generate
```

## Codebase discovery

This project uses codebase-memory-mcp to maintain a knowledge graph. Prefer the
graph over broad text searches when the tools are available:

1. `search_graph` — find functions, classes, variables, and implementations.
2. `trace_path` — inspect callers, callees, and data flow.
3. `get_code_snippet` — read a specific symbol found through the graph.
4. `query_graph` — complex structural queries.
5. `get_architecture` — high-level project overview.

Use `rg` for string literals, diagnostics, documentation, configuration, and
when graph results are insufficient.

## Compatibility rules

- Avoid APIs introduced after iOS 12 in `iPadClient/`, unless guarded by an
  availability check with a tested fallback.
- Keep the iPad UI in UIKit; SwiftUI does not support the deployment target.
- Prefer Darwin sockets and frameworks already shipped by iOS 12.
- H.264 changes must remain decodable by the Apple A7 hardware decoder. The
  tested profile is Constrained High, 2048×1536 at 30 FPS and 18 Mbps on the
  exact A1474/iOS 12.5.8 device, despite Apple's documented 1080p limit.
- ScreenCaptureKit output is YUV 4:2:0 to avoid unnecessary BGRA conversion.
- Prevent unbounded frame queues. Any frame-dropping strategy must account for
  H.264 prediction dependencies and keyframe recovery.
- Keep the cursor enabled in the captured stream.

## Undocumented API and licensing

The Mac virtual monitor uses undocumented `CGVirtualDisplay` runtime classes.
Treat changes in `MacHost/VirtualDisplayBridge.h` and `.m` as high risk and test
them on a disposable development session before release.

The declarations are adapted from the GPL-3.0 SimpleDisplay project. Preserve
the source attribution, GPL-3.0-only license, and notices. Do not replace the
repository license with an incompatible license.

## Signing and sensitive data

Never commit:

- Apple Development Team IDs.
- Device UDIDs or serial numbers.
- Apple IDs, email addresses, passwords, tokens, or API keys.
- Provisioning profiles, certificates, private keys, signed `.ipa` files, or
  built `.app` bundles.
- Absolute user home-directory paths or private diagnostic logs.

Each contributor selects their own Personal Team locally in Xcode. Keep signing
configuration portable in `project.yml`.

## Build and verification

Generate the project before building:

```sh
xcodegen generate
```

Compile the Mac host without requiring a local signing identity:

```sh
xcodebuild -project iPadDisplay.xcodeproj \
  -scheme iPadDisplayHost \
  -configuration Release \
  -derivedDataPath .build/mac-release \
  CODE_SIGNING_ALLOWED=NO build
```

Compile the iPad client for the generic device target:

```sh
xcodebuild -project iPadDisplay.xcodeproj \
  -scheme iPadDisplayClient \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath .build/ios-release \
  CODE_SIGNING_ALLOWED=NO build
```

For runtime validation, use a locally signed host and client. Confirm:

1. The host has zero windows and one menu-bar item.
2. Maximum Sharpness reports 2048×1536 with a 1024×768 HiDPI UI.
3. More Space reports 2732×2048 with a 1366×1024 HiDPI UI while the transmitted
   video remains 2048×1536.
4. The display is extended, not mirrored.
5. The iPad receives live video and the cursor over USB.
6. Unplugging and reconnecting does not crash either app.
7. No new screen-recording permission loop was introduced.

## Change discipline

- Keep changes focused and preserve unrelated work.
- Update `README.md` when requirements, compatibility, resolution, installation,
  or user-visible behavior changes.
- Regenerate the knowledge graph after meaningful code changes when the MCP is
  available.
- Do not commit build products or derived data.
- Document any test that requires private Apple device-support files; never
  redistribute those files in this repository.
