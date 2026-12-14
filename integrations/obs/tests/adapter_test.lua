-- Load the real OBS script with in-memory replacements for OBS and the file.
local logs, updates = {}, {}
local active_timer, current_bytes
local OBS_PROPERTY_TEXT = 1
local OBS_PROPERTY_BOOL = 2
local OBS_TEXT_DEFAULT = 0
local OBS_TEXT_MULTILINE = 2
local OBS_TEXT_PASSWORD = 1
local OBS_TEXT_INFO = 3
local sources = {
    header = {name = "header", id = "text_gdiplus", text = "old header"},
    body = {name = "body", id = "text_gdiplus", text = "old body"},
    footer = {name = "footer", id = "text_ft2_source", text = "old footer"},
    pango = {
        name = "pango",
        id = "text_pango_source",
        text = "old pango",
        from_file = false,
        props = {
            text = {type = OBS_PROPERTY_TEXT, text_type = OBS_TEXT_MULTILINE},
            from_file = {type = OBS_PROPERTY_BOOL},
        },
    },
    markdown_plugin = {
        name = "markdown_plugin",
        id = "thirdparty_markdown_source",
        markdown = "old md",
        props = {
            markdown = {type = OBS_PROPERTY_TEXT, text_type = OBS_TEXT_MULTILINE},
        },
    },
    settings_only_text = {
        name = "settings_only_text",
        id = "custom_text_node",
        text = "old fallback",
        defaults = {text = ""},
    },
    browser = {
        name = "browser",
        id = "browser_source",
        url = "https://example.com",
        props = {
            url = {type = OBS_PROPERTY_TEXT, text_type = OBS_TEXT_DEFAULT},
            info = {type = OBS_PROPERTY_TEXT, text_type = OBS_TEXT_INFO},
        },
    },
}
local source_refs, settings_refs, properties_refs, enum_refs = 0, 0, 0, 0

obslua = {
    OBS_PROPERTY_TEXT = OBS_PROPERTY_TEXT,
    OBS_PROPERTY_BOOL = OBS_PROPERTY_BOOL,
    OBS_TEXT_DEFAULT = OBS_TEXT_DEFAULT,
    OBS_TEXT_MULTILINE = OBS_TEXT_MULTILINE,
    OBS_TEXT_PASSWORD = OBS_TEXT_PASSWORD,
    OBS_TEXT_INFO = OBS_TEXT_INFO,
    OBS_PATH_FILE = 0,
    OBS_COMBO_TYPE_EDITABLE = 1,
    OBS_COMBO_FORMAT_STRING = 2,
    script_log = function(_, message) logs[#logs + 1] = message end,
    timer_add = function(callback, interval)
        assert(not active_timer and interval == 250)
        active_timer = callback
    end,
    timer_remove = function() active_timer = nil end,
    obs_data_get_string = function(data, key) return data[key] or "" end,
    obs_data_get_int = function(data, key) return data[key] end,
    obs_data_get_bool = function(data, key) return data[key] == true end,
    obs_data_set_string = function(data, key, value) data[key] = value end,
    obs_data_has_user_value = function(data, key) return data[key] ~= nil end,
    obs_data_has_default_value = function(data, key) return data.defaults and data.defaults[key] ~= nil end,
    obs_get_source_by_name = function(name)
        if sources[name] then source_refs = source_refs + 1 end
        return sources[name]
    end,
    obs_enum_sources = function()
        enum_refs = enum_refs + 1
        local list = {}
        for _, source in pairs(sources) do list[#list + 1] = source end
        return list
    end,
    source_list_release = function() enum_refs = enum_refs - 1 end,
    obs_source_get_name = function(source) return source.name end,
    obs_source_get_unversioned_id = function(source) return source.id end,
    obs_source_properties = function(source)
        if not source.props then return nil end
        properties_refs = properties_refs + 1
        return source.props
    end,
    obs_properties_create = function() return {lists = {}} end,
    obs_properties_add_path = function() end,
    obs_properties_add_text = function() end,
    obs_properties_add_int = function() end,
    obs_properties_add_list = function(props, name)
        local list = {}
        props.lists[name] = list
        return list
    end,
    obs_property_list_add_string = function(list, label) list[#list + 1] = label end,
    obs_properties_get = function(props, key) return props[key] end,
    obs_property_get_type = function(prop) return prop.type end,
    obs_property_text_type = function(prop) return prop.text_type end,
    obs_properties_destroy = function() properties_refs = properties_refs - 1 end,
    obs_source_get_settings = function(source)
        settings_refs = settings_refs + 1
        return source
    end,
    obs_source_update = function(source)
        updates[#updates + 1] = source.text or source.markdown
    end,
    obs_source_release = function() source_refs = source_refs - 1 end,
    obs_data_release = function() settings_refs = settings_refs - 1 end,
}
script_path = function() return root end
dofile(root .. "zestage_markdown.lua")

local open = io.open
local opens, closes = 0, 0
io.open = function(path, mode)
    assert(path == "overlay.md" and mode == "rb")
    if not current_bytes then return nil end
    opens = opens + 1
    return {
        read = function() return current_bytes end,
        close = function() closes = closes + 1 end,
    }
end
local settings = {
    path = "overlay.md", interval = 250,
    header = "header", body = "body", footer = "footer",
}
script_update(settings)
active_timer()
active_timer()
assert(#logs == 1 and #updates == 0, "missing file must retain text and log once")
current_bytes = "<type>lyrics</type>\n<header>Hymn</header>\n<body>Line</body>\n<footer>Author</footer>\n"
active_timer()
assert(#updates == 3 and sources.body.text == "Line")
active_timer()
assert(#updates == 3, "unchanged snapshots must skip updates")
current_bytes = "<header>Incomplete</header>"
active_timer()
active_timer()
assert(#updates == 3 and #logs == 3, "malformed snapshots must retain all fields and log once")
current_bytes = "<type>bible</type>\n<header></header>\n<body></body>\n<footer></footer>\n"
active_timer()
assert(#updates == 6 and sources.header.text == "" and sources.body.text == "" and sources.footer.text == "")
settings.body = "renamed"
script_update(settings)
active_timer()
assert(#updates == 6)
sources.renamed = {id = "text_ft2_source", text = "new source", from_file = true}
active_timer()
assert(#updates == 6 and sources.renamed.text == "new source")
sources.renamed.from_file = false
active_timer()
assert(#updates == 7 and sources.renamed.text == "")
settings.footer = "renamed"
script_update(settings)
assert(not active_timer and logs[#logs]:find("different Text source"))
settings.footer = ""
script_update(settings)
assert(active_timer)

-- Third-party text source discovery in script_properties()
local props = script_properties()
local discovered = {}
for _, name in ipairs(props.lists.body) do discovered[name] = true end
assert(discovered.header and discovered.body and discovered.footer, "built-in text sources must be listed")
assert(discovered.pango and discovered.markdown_plugin and discovered.settings_only_text,
    "third-party text sources must be listed")
assert(not discovered.browser, "non-text sources must not be listed")

-- Third-party text sources receive updates and enforce file-mode safety
current_bytes = "<type>lyrics</type>\n<header>Title</header>\n<body>Verse 1</body>\n<footer>Credits</footer>\n"
sources.pango.from_file = true
settings.header = "pango"
settings.body = "markdown_plugin"
settings.footer = "settings_only_text"
script_update(settings)
active_timer()
assert(sources.pango.text == "old pango", "third-party source with from_file enabled must not be overwritten")
assert(sources.markdown_plugin.markdown == "Verse 1", "third-party markdown source must update its text key")
assert(sources.settings_only_text.text == "Credits", "settings-fallback text source must update")
sources.pango.from_file = false
active_timer()
assert(sources.pango.text == "Title", "third-party source must update once from_file is disabled")

-- Non-text source is rejected gracefully if typed manually
settings.footer = "browser"
script_update(settings)
active_timer()
assert(logs[#logs]:find("Choose a Text source"), "non-text source must log a warning")

script_unload()
assert(not active_timer and opens == closes and source_refs == 0 and settings_refs == 0
    and properties_refs == 0 and enum_refs == 0)
io.open = open
print("OBS adapter checks passed")

-- An HTTP request can remain pending across ticks. Completed responses alone
-- update OBS and trigger the selected outage policy.
settings.header, settings.body, settings.footer = "header", "pango", "footer"
sources.pango.markup = true
current_bytes = '<type>lyrics</type>\n<header>A &amp; B</header>\n<body><span weight="bold">Live &lt;3</span></body>\n<footer></footer>\n'
io.open = function()
    return {read = function() return current_bytes end, close = function() end}
end
script_update(settings)
active_timer()
assert(sources.pango.text == '<span weight="bold">Live &lt;3</span>', "Pango source must receive validated markup")
assert(sources.header.text == "A & B", "standard text source must receive plain text")
sources.pango.markup = false
active_timer()
assert(sources.pango.text == "Live <3", "markup-disabled source must receive plain text")
script_unload()
io.open = open

local original_dofile = dofile
local response_code, response_body, response_error, closed
dofile = function(name)
    assert(name == root .. "zestage_http.lua")
    return {open = function(url)
        assert(url == "http://192.0.2.10:7777/overlay.md")
        return {
            poll = function() return response_code, response_body, response_error end,
            close = function() closed = (closed or 0) + 1 end,
        }
    end}
end
local http_settings = {
    input = "http", url = "http://192.0.2.10:7777/overlay.md",
    interval = 250, body = "body",
}
sources.body.text = "preset"
script_update(http_settings)
active_timer()
assert(sources.body.text == "preset", "pending requests should leave text in place")
response_code = 200
response_body = '<type>lyrics</type>\n<header></header>\n<body><span style="italic">Live</span></body>\n<footer></footer>\n'
active_timer()
assert(sources.body.text == "Live", "HTTP Markdown should update the mapped source")
response_code, response_error = 0, "Transport timed out"
active_timer()
assert(sources.body.text == "Live", "hold is the default on failure")
http_settings.on_disconnect = "clear"
script_update(http_settings)
assert(closed == 1, "settings update closes the old HTTP client")
active_timer()
assert(sources.body.text == "", "clear removes stale text on failure")
response_code, response_error = 200, nil
active_timer()
assert(sources.body.text == "Live", "recovery redraws an unchanged snapshot")
response_code = 204
active_timer()
assert(sources.body.text == "", "a reachable feed with no snapshot is empty")
response_code = 200
response_body = "<type>lyrics</type>\n<header></header>\n<body></body>\n<footer></footer>\n"
active_timer()
assert(sources.body.text == "", "an intentionally empty snapshot clears text")
response_code = 503
active_timer()
assert(sources.body.text == "", "disabled HTTP feed is unavailable")
script_unload()
assert(closed == 2 and not active_timer, "unload closes the client and stops polling")
dofile = original_dofile
assert(source_refs == 0 and settings_refs == 0)
print("HTTP adapter pending, drop policies, recovery, and cleanup passed")
