# Display Zestage Markdown text in OBS Studio

The OBS script copies the header, body, and footer from a Zestage Markdown snapshot into existing OBS Text sources. OBS controls how the text looks and where it appears in your scene.

## Install and configure

1. [Enable Markdown text output in Zestage](./MARKDOWN_TEXT_OUTPUT.md) and copy the file path.
2. In OBS, create a Text source for each field you want to show. Built-in **Text (GDI+)** and **Text (FreeType 2)** sources as well as third-party OBS text plugins (such as Text Pango, Text Pthread, or custom text/markdown sources) are recognized automatically. Leave **Read from file** off if the source provides one. Set the font, color, wrapping, and position in OBS. [OBS Text Sources guide](https://obsproject.com/kb/text-sources)
3. Keep [zestage_markdown.lua](../integrations/obs/zestage_markdown.lua) and [zestage_snapshot.lua](../integrations/obs/zestage_snapshot.lua) in the same directory. In OBS, open **Tools → Scripts**, click **+**, and load **zestage_markdown.lua**. [OBS Scripting Guide](https://obsproject.com/kb/scripting-guide)
4. Select the exported file under **Zestage Markdown file**. Map each field you want to show to a different source. Leave unused fields unassigned. The default polling interval is 250 ms.

## Rehearse before going live

- Take a Bible passage live, then a song. Check that each source receives the right text and that multiline lyrics wrap as expected.
- Try Clear while the Bible or song is live. The mapped sources should go blank. Release Clear and confirm that the text returns.
- Try Freeze and advance the cue. The sources should hold the frozen text until you release Freeze. A Deck leaves the last text in place. Hide the mapped sources in OBS if you want that text off stream.

## Troubleshoot

| Symptom | What to check |
| --- | --- |
| OBS shows literal tags | Ensure the script is loaded and the source has **Read from file** turned off. |
| The source was renamed or replaced | Enter its current name in the script settings. The log also identifies missing sources and duplicate assignments. |
| The log shows a read or parse error | Check the path and folder permissions. Take another eligible cue live to regenerate the file. The script keeps the last displayed text and retries automatically. If a Windows path with non-ASCII characters cannot be opened by the Lua runtime, use an ASCII-only destination. |
| The old text stays visible when a Deck goes live or export is disabled | Hide the relevant OBS sources as part of the scene change. |

For another application, use the [format specification, parser API, and fixtures](./MARKDOWN_SNAPSHOT_FORMAT.md).
