---
title: Shortcuts & Deckboard
description: Customize keyboard presets and enable Windows background hotkeys for Deckboard and Stream Deck workflows.
---

Zestage supports fully customizable shortcuts, three built-in presets (**Zestage Default**, **ProPresenter Style**, and **Worship Minimal**), and optional **Windows Background Shortcuts** so hardware macro decks work even when Zestage is not the focused window.

## Customizing Shortcuts

1. Open **Settings → Shortcuts** (or press `Ctrl+,`).
2. Choose a preset profile or click any action to record a primary or alternate keybinding.
3. If an alternate keybinding conflicts with another action, click **Reassign** to move just that combination while keeping your primary binding and other alternates intact.

## Using Deckboard & OBS on the Same Windows PC

When OBS Studio and Zestage run on the same computer, clicking inside OBS takes window focus away from Zestage. Enable **Background Shortcuts** for the specific actions your Deckboard controls:

1. In Zestage, go to **Settings → Shortcuts**.
2. Configure the shortcut you want (for example, Next Slide, Previous Slide, Blackout, or Clear Text).
3. Open that action's **globe menu** and check the binding to enable **Run in background**.
4. In **Deckboard**, assign your button to the exact same **Keypress**.
   - **Deckboard Desktop Touch Mode (same PC):** Use **Multi Actions** with a single **Keypress** step instead of a plain Keypress action so Windows receives the proper scan code.

<Warning>

Background shortcuts start **off** for every binding. Any key you enable for background use is reserved system-wide while Zestage is running—including ordinary typing keys—so prefer function keys or modifier combinations (like `Ctrl+Alt+...` or `F13–F24` / `Ctrl+Shift+...`) if you also type in other apps during the service. If Windows or another app already reserves a combination, Zestage displays a registration message next to that action.

</Warning>
