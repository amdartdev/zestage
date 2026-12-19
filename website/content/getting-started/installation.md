---
title: Installation & Portable Mode
description: How to install Zestage on Windows or run it directly from a USB drive.
---

## System Requirements

Zestage is engineered to run smoothly on modest church computers:

- **Operating System:** Windows 10 or Windows 11 (64-bit) *(macOS and Linux builds are supported from source)*
- **Memory:** 4 GB RAM minimum
- **Graphics:** Any integrated GPU (Intel HD / AMD / NVIDIA)
- **Disk Space:** Under 50 MB for the app, plus space for any Bibles, songbooks, and media you add

## Option 1: Windows Installer (Recommended for Booth PCs)

1. Download **`ZestageSetup-<version>-x64.exe`** from the GitHub Releases page.
2. Double-click the installer and follow the setup wizard.
3. Launch **Zestage** from the Start Menu or Desktop shortcut.

Your Bibles, songbooks, service plans, and settings are stored safely in your Windows user profile (`%APPDATA%`), so upgrading to a newer release keeps your entire library intact.

<Info>

Because Zestage is an open-source release without a paid commercial code-signing certificate, Windows SmartScreen may show *"Windows protected your PC"* on first run. Click **More info → Run anyway** after verifying the file's SHA-256 hash against `SHA256SUMS.txt` on the Releases page.

</Info>

## Option 2: Portable Mode (USB Drive or Shared Laptop)

Portable Mode keeps Zestage and its data self-contained in one folder—ideal for traveling worship teams or shared church laptops.

1. Download **`Zestage-<version>-windows-portable.zip`** from Releases.
2. Extract the ZIP to a folder on your USB drive or desktop.
3. Run **`zestage.exe`** directly from that folder.

The portable ZIP includes a `portable.dat` marker file so Zestage keeps its configuration alongside the executable instead of writing to the host computer's user profile.

## Updating Zestage

- **Installer users:** Download and run the new `ZestageSetup` installer. Your existing SQLite library and settings are preserved automatically.
- **Portable users:** Extract the new portable ZIP and copy your existing library database (`zestage_library.db`) and settings into the updated folder.

## Evaluation & Offline Licensing

Zestage uses a church-friendly **perpetual evaluation** model:

- Every feature works offline from day one with **zero watermarks and zero feature lockouts**.
- After 40 days of evaluation, a single dismissible reminder appears once on startup (never on your projector, OBS overlay, NDI stream, or Stage Monitor).
- To activate a purchased license offline, open **Settings → License & About**, paste your `ZESTAGE-LIC1...` key (or click **Load .zlic File**), and click **Activate License**.
- [Buy a Zestage license](/license) to receive your key by email after payment is confirmed.

