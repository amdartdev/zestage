---
title: OBS Studio & Markdown Output
description: Connect Zestage to OBS Studio using either a live Browser Source overlay or the Markdown Text Output Lua script.
---

Zestage gives livestream teams two reliable ways to send lyrics and scripture into OBS Studio.

## Method 1: OBS Browser Source (Fastest Setup)

Use this method if you want Zestage's styled lower-thirds, typography, and live scripture highlights rendered automatically.

1. In Zestage, make sure the local broadcast server is running (default port `7777`).
2. In **OBS Studio**, add a **Browser** source to your scene.
3. In **Settings → Broadcast → Local feeds**, copy the **OBS overlay** URL into the browser source. Zestage automatically uses the booth computer's network IP. For OBS running on the same computer, select **Use localhost**. You can also enter a custom IPv4 address or host name and select **Apply host**.
4. Set Width to `1920` and Height to `1080`.
5. Press `F7` in Zestage anytime to toggle the OBS lower-third overlay.

<Info>

Because `/overlay` renders on a transparent background, your lower-third lyrics and scriptures sit cleanly over your live camera feed.

</Info>

## Method 2: Markdown Text Output (Native OBS Text Sources)

Use this method if your OBS scene relies on native OBS **Text (GDI+)** or **Text (FreeType 2)** sources (or third-party Pango text sources) styled directly inside OBS.

1. In Zestage, open **Settings → Broadcast → Markdown text output**.
2. Enable **Markdown text output** and choose a destination `.md` file path (or enable the local HTTP Markdown snapshot feed).
3. In **OBS Studio**, go to **Tools → Scripts**, click **`+`**, and load `integrations/obs/zestage_markdown.lua`.
4. Point the script to your Zestage `.md` file (or HTTP feed URL) and bind your OBS text sources for **Header**, **Body**, and **Footer**.

Whenever you change slides, toggle Clear/Blackout, or add live text decorations, Zestage writes an atomic snapshot so OBS updates cleanly without partial reads.
