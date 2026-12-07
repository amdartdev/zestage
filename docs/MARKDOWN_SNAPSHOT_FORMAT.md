# Zestage Markdown snapshot format

This file carries the latest eligible live overlay from Zestage. A reader gets the cue type and three plain-text fields. An independent [Lua 5.1 parser](../integrations/obs/zestage_snapshot.lua) and [language-neutral fixtures](../integrations/obs/tests/snapshots.json) are available for implementing another reader.

## Wire format

```text
<type>lyrics</type>
<header>Hymn &amp; Response</header>
<body>Amazing grace
How sweet the sound</body>
<footer></footer>
```

- Read the full snapshot as UTF-8 without a byte-order mark. The tags are lowercase, have no attributes, and occur exactly once in the order shown.
- The writer uses LF separators and ends the file with LF. Readers accept LF or CRLF between sections and one optional final line break. Spaces and line breaks inside a value are preserved.
- The exact type is `bible` for scripture or `lyrics` for a song. The original format starts at `<header>`. Readers accept that format with an absent type. Content type is metadata and can drive independent presentation logic.
- In text fields, the writer escapes `&` as `&amp;`, `<` as `&lt;`, and `>` as `&gt;`. Extract the field boundaries before decoding, then decode those three entities in one pass. For example, `&amp;lt;` decodes to the literal string `&lt;`. Keep the results as plain text. In a browser, assign them with `textContent` and preserve line breaks with CSS.
- Reject invalid UTF-8, unknown or misplaced tags, unsupported type values, unescaped reserved characters, unknown entities, NUL bytes, and extra content outside the fields. Zestage replaces a NUL in cue text with U+FFFD before writing. Validate the full snapshot before applying any field.

## Reader behavior

1. Reopen the same path each poll, read it in binary mode, and close the handle promptly. Zestage replaces the file after writing the complete snapshot.
2. On a read or parse failure, retain the last successful display and try again on a later poll. A Windows file-sharing violation can occur briefly during replacement.
3. Apply all valid fields, including empty strings. Render a valid empty field as blank. A successful reread may be identical to the prior one.

Clear, Blackout, and Logo can publish three empty fields while preserving the eligible cue’s type. Freeze holds the effective cue and its type. Decks and disabled export leave the previous file in place. The file carries no timestamp, connection signal, or Deck event. Enable any stale-content policy in your application separately from parsing.

## Lua API and conformance

Call `parser.parse(bytes)` to get a table with `type`, `header`, `body`, and `footer`. The type is `nil` for legacy content. On failure, it returns `nil` plus a diagnostic code. The parser performs no file I/O.

| Code | Meaning |
| --- | --- |
| `invalid_input` | The input was not a byte string. |
| `invalid_utf8` | The byte string was not well-formed UTF-8. |
| `invalid_type` | The leading type section was incomplete or its value was unsupported. |
| `invalid_structure` | The sections, separators, or surrounding bytes did not match the snapshot format. |
| `invalid_text` | A text field held an unescaped reserved character, an unsupported entity, or a NUL byte. |

The fixture array provides an `input` UTF-8 string or `input_hex` byte sequence and either the expected parsed fields or an error code. Use the same inputs to check parsers written in other languages.

Run the Lua parser fixtures and mocked OBS adapter checks from the repository root.

```powershell
python integrations/obs/tests/run_tests.py --lua lua
python integrations/obs/tests/run_tests.py --lua-library "C:/Program Files/obs-studio/bin/64bit/lua51.dll"
```
