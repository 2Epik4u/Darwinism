# Darwinism iOS Sync Import (`darwinism-import`)

Companion jailbreak CLI tool that scans the music staged by Darwinism iTunes
(`Media/DarwinismSync/Music/darwinism-sync-manifest.json`), skips duplicates
already in the native Music library, and imports new tracks via **MImport**
when installed.

Designed for minimal dependencies (Foundation + MediaPlayer only) so it runs
on **iOS 5 through iOS 16+** (rootful and rootless), including **iPhone 7+ on
iOS 10 (meridianfix)**.

## Building with Theos (on Linux)

1. Install Theos: <https://theos.dev/docs/installation-linux>
2. Build for **iOS 5–14 (rootful, e.g. iOS 10 meridianfix)**:
   ```bash
   make package
   ```
3. Build for **iOS 15–16+ (rootless)**:
   ```bash
   THEOS_PACKAGE_SCHEME=rootless make package
   ```

*(For 32-bit iOS 5–10 devices, set `ARCHS := armv7 arm64` in `Makefile` with a matching SDK.)*

## Requirements on device

- **MImport** (`com.julioverne.mimport`) — declared as a dependency in `control`.
- Jailbroken iOS 5–16+ (rootful or rootless).

## Usage on device (SSH / NewTerm)

1. In Darwinism iTunes, connect your iPhone/iPad/iPod touch, check
   **Stage in Media/DarwinismSync/Music for Jailbreak MImport**, and click **Sync**.
2. On the device:
   ```bash
   darwinism-import --list      # verify staged manifest
   darwinism-import --dry-run   # check duplicates against Music library
   darwinism-import             # import via MImport
   ```
