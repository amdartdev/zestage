---
title: Troubleshooting & FAQ
description: Quick solutions for common Sunday-morning booth issues.
---

## The projector shows my desktop wallpaper instead of slides
1. Confirm Windows Display Settings is set to **Extend these displays** (not Duplicate).
2. Open **Settings → Displays** in Zestage, verify the correct secondary monitor is selected, and press `F5` to launch the Live Projector Output window.

## My slides aren't changing on the projector
Check the top live safety bar for **Freeze (`F`)**, **Blackout (`B`)**, **Clear (`C`)**, or **Logo (`L`)**. If **Freeze** is active, the projector holds the frozen slide until you click **Freeze** (or press `F`) again.

## Deckboard buttons stop working when I click OBS Studio
Enable **Run in background** for those specific shortcuts in **Settings → Shortcuts** (via each action's globe menu). If you are using Deckboard's desktop Touch Mode on the same PC, trigger the key through a **Multi Actions** button with one **Keypress** step. See [Shortcuts & Deckboard](/broadcast/shortcuts).

## Windows says a global hotkey could not be registered
Another app (or Windows itself) has already claimed that key combination. Pick a different modifier combination (such as `Ctrl+Shift+...` or `Ctrl+Alt+...`) in **Settings → Shortcuts**.

## OBS Browser Source is blank
1. Check that Zestage's broadcast server is enabled in **Settings → Broadcast** and note the port number (default `8080`).
2. Confirm your OBS Browser Source URL matches `http://localhost:<port>/overlay`.
3. Press `F7` in Zestage to make sure the overlay is not hidden, and make sure a live slide is active.

## A tablet on church Wi-Fi cannot open `/stage`
1. Make sure the tablet and the booth PC are on the **same local network / VLAN**.
2. Use the booth PC's local IP address (for example `http://192.168.1.42:8080/stage`), not `localhost`.
3. Allow **Zestage** through **Windows Defender Firewall** on Private networks if prompted.

## Windows SmartScreen warns about the installer
Because Zestage is an independent open-source release without a commercial code-signing certificate, Windows SmartScreen may prompt on first run. Verify the download against `SHA256SUMS.txt` from the official GitHub Release, then choose **More info → Run anyway**.
