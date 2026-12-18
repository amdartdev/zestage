---
title: Stage Confidence Monitor
description: Give pastors and worship teams a live clock, countdown timer, up-next preview, chords, and private booth alerts on any screen or tablet.
---

The **Stage Confidence Monitor** runs inside Zestage's built-in local web server, so any back-wall TV, laptop, iPad, or phone on your church Wi-Fi can open it in a browser—no extra app install required.

## Opening the Stage View

1. Open **Settings → Broadcast → Local feeds** and copy the **Stage feed** URL. Zestage automatically selects the booth computer's current network IP and uses port `7777` by default. To select another network address, enter a host or choose a detected address. Use **Use localhost** when the stage browser runs on the booth computer.
2. Open the URL on your stage display or tablet. Append a mode as shown below:

| Mode | URL | Best For |
| :--- | :--- | :--- |
| **Default / Pulpit** | `http://<booth-ip>:7777/stage?mode=pulpit` | Pastors & speakers (current slide, private notes, countdown timer) |
| **Musician** | `http://<booth-ip>:7777/stage?mode=musician` | Worship band (current lyrics with inline chords + Up Next preview) |
| **Timer** | `http://<booth-ip>:7777/stage?mode=timer` | Large high-contrast clock & segment countdown |

## Countdown Timers & Presets

Open the **Stage Monitor** workspace in Zestage to control the stage timer:

- Switch between **Countdown**, **Stopwatch**, and **To Time** (count down to a specific clock time like `11:30`).
- Use quick presets (`5m`, `10m`, `15m`, `20m`, `30m`, `45m`) or nudge the running timer by `-5m`, `-1m`, `+1m`, or `+5m`.
- Label segments (*Sermon*, *Worship*, *Pre-Service*, *Offering*, or a custom label) and toggle **Allow overtime**.

## Private Speaker Notes & Booth Alerts

- **Private Speaker Notes:** Click **Edit Live** in the Stage Monitor workspace to add or update private notes for the current slide. These notes appear **only** on `/stage` and never on the sanctuary projector or livestream.
- **Booth Alerts:** Send one-click stage alerts (*"5 minutes remaining"*, *"Wrap up for closing hymn"*, *"Mic 2 battery low"*, or a custom message) directly to the stage screen without the congregation seeing them.
