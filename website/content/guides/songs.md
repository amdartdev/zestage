---
title: Songs, Chords & Catalog
description: Import your church songbooks, transpose chords for musicians, and install starter or custom catalog feeds.
---

## Installing Starter Songbooks (Offline-Ready)

1. Open **Library → Songs** and click **Catalog**.
2. Browse the built-in starter collections (such as *Classic Public Domain Hymns* and *Classic Christmas Carols*) plus any subscribed community or church feeds.
3. Click **Install** on a single songbook, or check multiple songbooks and click **Install Selected** / **Install All**.

## Importing Your Church's Existing Songs

Click **Import** in the Songs library to bring in songs or full collections from any of these formats:

- **Zestage Open Format:** `.zsongs`, `.json`
- **ChordPro:** `.cho`, `.pro`, `.chopro`, `.crd`, `.chordpro`
- **OpenLyrics XML:** `.xml`
- **SongSelect / Plain Text:** `.txt`, `.usr`
- **OpenLP Database:** `.sqlite`
- **Legacy VideoPsalm:** `.vpc` *(unencrypted archives)*
- **ZIP Archives:** `.zip` bundles containing supported song files

## Creating & Editing Songs

1. Click **New Song** (or edit any existing song) to open the **Song Editor**.
2. Use the **Stanzas** tab to organize `Verse 1`, `Chorus`, `Bridge`, and custom tags, or switch to **Quick Paste (Text / ChordPro)** to paste lyrics and split them into stanzas in one click.
3. Set the song's **Collection**, **Author**, **Musical Key**, and **CCLI #**.

## Inline Chords & Transposition

Zestage understands inline bracketed chords inside lyrics, such as:

> `[G]Amazing [G7]grace, how [C]sweet the [G]sound`

- **Congregation Privacy:** Chords are shown on the **Stage Monitor** (for musicians) and hidden from the congregation's projector unless you explicitly enable them.
- **Instant Transposition:** Use the transpose controls to shift a song up or down in semitones on the fly without altering your saved master lyrics.

## Custom Church & Denomination Feeds

Multi-campus churches or denominations can host a single `manifest.json` feed so every booth stays in sync:

1. Open **Songs → Catalog → Custom Feeds & Publish**.
2. To **subscribe**, enter a feed name and its `https://`, `http://`, or `file://` manifest URL, then click **Add Feed**.
3. To **publish**, select one or more local songbooks and export a ready-to-host `.zsongs` + `manifest.json` bundle with automatic SHA-256 checksums.
