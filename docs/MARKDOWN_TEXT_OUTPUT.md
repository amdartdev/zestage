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

Exported text excludes chords, speaker notes, stage alerts, and visual styling such as highlights, backgrounds, font settings, and region coordinates.

## File format

Every snapshot contains exactly three tag pairs in this order. Values can span lines, and empty sections retain their tags.

```text
<header>Hymn &amp; Response</header>
<body>Amazing grace
How sweet the sound</body>
<footer></footer>
```

Read the file as UTF-8. Extract the contents of each tag pair before decoding `&amp;`, `&lt;`, and `&gt;`. Decode once and preserve line breaks. In this example, the header is `Hymn & Response`, the body has two lines, and the footer is an empty string. Pass the decoded values to your renderer as plain text.

### Example parser in Python

```python
import re

SNAPSHOT = re.compile(
    r"<header>(.*?)</header>\n<body>(.*?)</body>\n<footer>(.*?)</footer>\n?",
    re.DOTALL,
)
ENTITIES = {"&amp;": "&", "&lt;": "<", "&gt;": ">"}


def parse_snapshot(text):
    match = SNAPSHOT.fullmatch(text)
    if match is None:
        raise ValueError("Expected header, body, and footer tags")
    values = [
        re.sub(r"&(?:amp|lt|gt);", lambda entity: ENTITIES[entity[0]], value)
        for value in match.groups()
    ]
    return dict(zip(("header", "body", "footer"), values))
```

## Use the feed in OBS or another reader

- **OBS script or plugin.** Configure the reader with the copied path. Have it parse one snapshot per poll and pass the three values to your scene's text sources. Apply empty values as well so Clear can remove previously displayed text.
- **OBS Browser Source.** Point the source at a page served by your adapter. The adapter reads and parses the file and passes the values to the page for rendering. The native OBS Text source's **Read from file** mode displays file text directly, so pointing it at the `.md` file will show the tags. [OBS Browser Source guide](https://obsproject.com/kb/browser-source) · [OBS Text Sources guide](https://obsproject.com/kb/text-sources)
- **Polling and file locks.** Open the path afresh for each read and close the handle promptly. Zestage replaces the file with a complete snapshot and skips writes when the exported text is unchanged. Keep the last successfully parsed result if the file is temporarily unavailable or Windows reports a sharing violation, then try on the next poll.

## Troubleshoot

| What you see | What to check |
| --- | --- |
| The export switch is disabled | Choose a destination ending in `.md`. |
| **Waiting for a live Bible or song cue.** | Take a Bible passage or song live. Previewing it or taking a Deck live leaves the file alone. |
| **Could not write the Markdown file.** | Check that the destination folder exists and is writable. Close any reader holding the file open, then select **Retry**. A failed replacement preserves the previous snapshot. |
| The file updates, but text is missing | Check the region's visibility in the **Broadcast** layout and verify whether Clear, Blackout, Logo, or Freeze is active. |
| OBS shows tags or old text | Confirm that your reader uses the copied path, parses all three sections, and reopens the file each time. A Deck or disabled export leaves the last snapshot in place. |
