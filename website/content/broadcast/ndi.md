---
title: NDI Output
description: Stream live RGBA+Alpha video overlays over your church network to OBS Studio, vMix, or hardware switchers.
---

Zestage includes native **NDI** streaming so you can send full-screen projection or transparent lower-third overlays over gigabit Ethernet without HDMI capture cards.

## Prerequisites

Install the free **NDI Tools Runtime** on the booth computer (Zestage automatically detects NDI 6 Tools Runtime on Windows).

## Enabling NDI in Zestage

1. Open **Settings → Broadcast** or press `F6` to toggle NDI output.
2. On your receiving computer (running **OBS Studio** with the DistroAV/NDI plugin, **vMix**, or an NDI hardware decoder), add an **NDI Source** and choose:
   - **`Zestage (Live Output)`** — Full broadcast canvas
   - **`Zestage (Lower-Thirds RGBA)`** — Transparent alpha-channel overlay for keying directly over cameras

<Info>
For the smoothest frame rates, connect both the Zestage PC and your streaming PC via wired Gigabit Ethernet rather than Wi-Fi.
</Info>
