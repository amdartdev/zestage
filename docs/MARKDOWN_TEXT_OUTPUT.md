# Markdown text output

Zestage can export the on-air Bible or song overlay to a local UTF-8 `.md` file. A reader can use the header, body, and footer as separate text fields in a stream layout. The export uses the visibility settings from the **Broadcast** layout in Output Layouts.

## Set up the feed

1. Open **Settings → Broadcast → Markdown text output**.
2. Select **Choose Markdown file** and save to a writable folder. The suggested filename is `zestage-overlay.md`. Choose a dedicated file because Zestage replaces its contents on each update.
3. Turn on **Export live Bible and song text**. Zestage remembers the path and switch setting across restarts.
4. Take a Bible passage or song live and look for **Markdown file updated.** Use **Copy Markdown path** to share the exact path with your reader.

If an eligible cue is already on air when you enable export, Zestage publishes its current text. Otherwise, Zestage waits for an eligible cue before writing.

## What happens on air

| Operator action | File behavior |
| --- | --- |
| Take a Bible passage or song live | Updates the file. Eligible text can include a secondary header and a secondary body when the slide displays it. |
| Preview a cue or advance the Stage preview | Leaves the file as it is. |
| Take a Deck or any other ineligible cue live | Leaves the last snapshot in place, even if the Deck contains a Bible slide. Hide the reader's source in OBS during the Deck if you want the previous text off stream. |
| Hide a region in the Broadcast layout | Writes an empty value for that region on an eligible cue. |
| Activate Clear, Blackout, or Logo | Writes three empty sections if the effective projected cue is eligible. |
| Activate Freeze | Holds the projected cue and its region visibility. Clear, Blackout, and Logo still take priority. Releasing Freeze resumes export from the current live cue if it is eligible. |
| Turn export off | Stops updates and leaves the last file in place. |

The body carries live text decorations as Pango markup. Highlight backgrounds, text colors, bold, italic, underline, strikethrough, and Spotlight dimming follow the live cue. Chords, speaker notes, stage alerts, slide backgrounds, font settings, and region coordinates stay out of the export.

## Share the snapshot with another PC

Start the broadcast server and turn on **Share Markdown over HTTP** in the same Broadcast settings. The feed uses the configured broadcast port at `http://<Zestage-PC-IP>:7777/overlay.md`. The HTTP switch is independent of the local file export. See the [OBS setup guide](./OBS_MARKDOWN_READER.md#connect-over-http-from-a-second-pc) for the URL and disconnect behavior.

## Connect a reader

Use the [OBS setup guide](./OBS_MARKDOWN_READER.md) for the included Lua script. Developers can use the [snapshot specification and fixtures](./MARKDOWN_SNAPSHOT_FORMAT.md) to build readers for other applications. Each export includes a content type of `bible` or `lyrics` and three text fields.

## Troubleshoot

| What you see | What to check |
| --- | --- |
| The export switch is disabled | Choose a destination ending in `.md`. |
| **Waiting for a live Bible or song cue.** | Take a Bible passage or song live. Previewing it or taking a Deck live leaves the file alone. |
| **Could not write the Markdown file.** | Check that the destination folder exists and is writable. Close any reader holding the file open, then select **Retry**. A failed replacement preserves the previous snapshot. |
| The file updates, but text is missing | Check the region's visibility in the **Broadcast** layout and verify whether Clear, Blackout, Logo, or Freeze is active. |
| OBS shows tags or old text | Confirm that your reader uses the copied path, parses all three sections, and reopens the file each time. A Deck or disabled export leaves the last snapshot in place. |
