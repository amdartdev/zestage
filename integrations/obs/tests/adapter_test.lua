-- Load the real OBS script with in-memory replacements for OBS and the file.
local logs, updates = {}, {}
local active_timer, current_bytes
local sources = {
    header = {id = "text_gdiplus", text = "old header"},
    body = {id = "text_gdiplus", text = "old body"},
    footer = {id = "text_ft2_source", text = "old footer"},
}
local source_refs, settings_refs = 0, 0

obslua = {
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
    obs_get_source_by_name = function(name)
        if sources[name] then source_refs = source_refs + 1 end
        return sources[name]
    end,
    obs_source_get_unversioned_id = function(source) return source.id end,
    obs_source_get_settings = function(source)
        settings_refs = settings_refs + 1
        return source
    end,
    obs_source_update = function(source) updates[#updates + 1] = source.text end,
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
script_unload()
assert(not active_timer and opens == closes and source_refs == 0 and settings_refs == 0)
io.open = open
print("OBS adapter checks passed")
