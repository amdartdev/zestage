local obs = obslua
local parser = dofile(script_path() .. "zestage_snapshot.lua")
local fields = {"header", "body", "footer"}
local builtin_sources = {
    text_gdiplus = {text_key = "text", file_keys = {"read_from_file"}},
    text_ft2_source = {text_key = "text", file_keys = {"from_file"}},
}
local fallback_text_keys = {"content", "markdown", "text_content", "body", "string", "message", "html"}
local generic_file_mode_keys = {"read_from_file", "from_file", "use_file"}
local text_id_patterns = {"text", "markdown", "title", "caption", "subtitle", "lyric", "ticker", "lower_third", "label"}
local path, url = "", ""
local input, on_disconnect = "file", "hold"
local http_client, http_error, http_transport
local empty_snapshot = {header = "", body = "", footer = ""}
local mapping = {}
local status = {}
local source_descriptors = {}
local last_bytes, last_snapshot, last_parse_error

local function is_text_like_id(id)
    local lowered = (id or ""):lower()
    for _, pattern in ipairs(text_id_patterns) do
        if lowered:find(pattern, 1, true) then return true end
    end
    return false
end

local function is_writable_text_property(prop)
    if not prop then return false end
    if obs.obs_property_get_type and obs.OBS_PROPERTY_TEXT ~= nil then
        if obs.obs_property_get_type(prop) ~= obs.OBS_PROPERTY_TEXT then return false end
    end
    if obs.obs_property_text_type then
        local text_type = obs.obs_property_text_type(prop)
        if (obs.OBS_TEXT_PASSWORD ~= nil and text_type == obs.OBS_TEXT_PASSWORD)
            or (obs.OBS_TEXT_INFO ~= nil and text_type == obs.OBS_TEXT_INFO) then
            return false
        end
    end
    return true
end

local function is_bool_property(prop)
    if not prop then return false end
    if obs.obs_property_get_type and obs.OBS_PROPERTY_BOOL ~= nil then
        return obs.obs_property_get_type(prop) == obs.OBS_PROPERTY_BOOL
    end
    return true
end

local function has_setting_key(settings, key)
    if obs.obs_data_has_user_value and obs.obs_data_has_user_value(settings, key) then
        return true
    end
    if obs.obs_data_has_default_value and obs.obs_data_has_default_value(settings, key) then
        return true
    end
    return false
end

local function inspect_text_source(source, existing_settings)
    local id = obs.obs_source_get_unversioned_id(source) or ""
    if builtin_sources[id] then return builtin_sources[id] end
    if id ~= "" and source_descriptors[id] then return source_descriptors[id] end

    local text_key
    local file_keys = {}
    local text_like = is_text_like_id(id)

    if obs.obs_source_properties and obs.obs_properties_get then
        local props = obs.obs_source_properties(source)
        if props then
            if is_writable_text_property(obs.obs_properties_get(props, "text")) then
                text_key = "text"
            elseif text_like then
                for _, key in ipairs(fallback_text_keys) do
                    if is_writable_text_property(obs.obs_properties_get(props, key)) then
                        text_key = key
                        break
                    end
                end
            end
            for _, key in ipairs(generic_file_mode_keys) do
                if is_bool_property(obs.obs_properties_get(props, key)) then
                    file_keys[#file_keys + 1] = key
                end
            end
            if obs.obs_properties_destroy then obs.obs_properties_destroy(props) end
        end
    end

    if not text_key then
        local settings = existing_settings or obs.obs_source_get_settings(source)
        if settings then
            if has_setting_key(settings, "text") then
                text_key = "text"
            elseif text_like then
                for _, key in ipairs(fallback_text_keys) do
                    if has_setting_key(settings, key) then
                        text_key = key
                        break
                    end
                end
            end
            if #file_keys == 0 then
                for _, key in ipairs(generic_file_mode_keys) do
                    if has_setting_key(settings, key) then
                        file_keys[#file_keys + 1] = key
                    end
                end
            end
            if not existing_settings then obs.obs_data_release(settings) end
        end
    end

    if not text_key then return nil end
    local lowered = id:lower()
    local pango = lowered:find("pthread", 1, true) or lowered:find("pango", 1, true)
    local descriptor = {text_key = text_key, file_keys = file_keys, pango = pango}
    if id ~= "" then source_descriptors[id] = descriptor end
    return descriptor
end

local function has_file_mode_enabled(settings, file_keys)
    for _, key in ipairs(file_keys) do
        if obs.obs_data_get_bool(settings, key) then return true end
    end
    return false
end

local function report(channel, message)
    if status[channel] == message then return end
    local recovered = status[channel] ~= nil and message == nil
    status[channel] = message
    if message then
        obs.script_log(obs.LOG_WARNING, message)
    elseif recovered then
        obs.script_log(obs.LOG_INFO, channel .. " recovered")
    end
end

local function read_file()
    local file = io.open(path, "rb")
    if not file then return nil, "Cannot open Markdown file. Retrying." end
    local bytes = file:read("*a")
    file:close()
    if not bytes then return nil, "Cannot read Markdown file. Retrying." end
    return bytes
end

local function parse_snapshot(bytes)
    if bytes ~= last_bytes then
        last_bytes = bytes
        last_snapshot, last_parse_error = parser.parse(bytes)
    end
    if last_parse_error then
        return nil, "Markdown snapshot rejected (" .. last_parse_error .. "). Retrying."
    end
    return last_snapshot
end

local function escape_markup(value)
    return (value:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function update_source(name, value, markup)
    local source = obs.obs_get_source_by_name(name)
    if not source then return "Text source unavailable: " .. name end

    local problem
    local settings = obs.obs_source_get_settings(source)
    local descriptor = inspect_text_source(source, settings)
    if descriptor then
        if has_file_mode_enabled(settings, descriptor.file_keys) then
            problem = "Turn off Read from file for text source: " .. name
        else
            if descriptor.pango and obs.obs_data_get_bool(settings, "markup") then
                value = markup or escape_markup(value)
            end
            if obs.obs_data_get_string(settings, descriptor.text_key) ~= value then
                obs.obs_data_set_string(settings, descriptor.text_key, value)
                obs.obs_source_update(source, settings)
            end
        end
    else
        problem = "Choose a Text source for: " .. name
    end
    obs.obs_data_release(settings)
    obs.obs_source_release(source)
    return problem
end

local function show_snapshot(snapshot)
    for _, field in ipairs(fields) do
        local source = mapping[field]
        if source ~= "" then
            local markup = field == "body" and snapshot.body_pango or nil
            report(field, update_source(source, snapshot[field], markup))
        end
    end
end

local function show_http_result(code, bytes, problem)
    local snapshot
    if code == 200 then
        snapshot, problem = parse_snapshot(bytes)
    elseif code == 204 then
        snapshot = empty_snapshot
    elseif not problem then
        problem = "Markdown feed returned HTTP " .. code .. ". Retrying."
    end
    report("Markdown feed", problem)
    if snapshot then
        show_snapshot(snapshot)
    elseif on_disconnect == "clear" then
        show_snapshot(empty_snapshot)
    end
end

local function poll()
    if input == "http" then
        if not http_client then
            show_http_result(0, nil, http_error)
            return
        end
        local code, bytes, problem = http_client:poll()
        if code then show_http_result(code, bytes, problem) end
        return
    end
    local bytes, problem = read_file()
    local snapshot
    if bytes then snapshot, problem = parse_snapshot(bytes) end
    report("Markdown file", problem)
    if snapshot then show_snapshot(snapshot) end
end

local function close_http()
    if http_client then http_client:close() end
    http_client, http_error = nil, nil
end

function script_description()
    return "Display Zestage's live Markdown header, body, and footer in OBS Text sources."
end

function script_defaults(settings)
    obs.obs_data_set_default_int(settings, "interval", 250)
    obs.obs_data_set_default_string(settings, "input", "file")
    obs.obs_data_set_default_string(settings, "on_disconnect", "hold")
end

function script_properties()
    source_descriptors = {}
    local properties = obs.obs_properties_create()
    local input_property = obs.obs_properties_add_list(properties, "input", "Markdown input",
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(input_property, "Local or shared file", "file")
    obs.obs_property_list_add_string(input_property, "HTTP feed", "http")
    obs.obs_properties_add_path(properties, "path", "Zestage Markdown file",
        obs.OBS_PATH_FILE, "Markdown (*.md)", nil)
    obs.obs_properties_add_text(properties, "url", "Zestage Markdown URL", obs.OBS_TEXT_DEFAULT)
    local disconnect_property = obs.obs_properties_add_list(properties, "on_disconnect", "If the HTTP feed drops",
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(disconnect_property, "Hold last text", "hold")
    obs.obs_property_list_add_string(disconnect_property, "Clear text", "clear")
    obs.obs_properties_add_int(properties, "interval", "Poll interval (ms)", 50, 5000, 50)
    local names = {}
    local sources = obs.obs_enum_sources()
    if sources then
        for _, source in ipairs(sources) do
            if inspect_text_source(source) then
                names[#names + 1] = obs.obs_source_get_name(source)
            end
        end
        obs.source_list_release(sources)
    end
    table.sort(names)
    for _, field in ipairs(fields) do
        local label = field:sub(1, 1):upper() .. field:sub(2) .. " source"
        local property = obs.obs_properties_add_list(properties, field, label,
            obs.OBS_COMBO_TYPE_EDITABLE, obs.OBS_COMBO_FORMAT_STRING)
        obs.obs_property_list_add_string(property, "", "")
        for _, name in ipairs(names) do
            obs.obs_property_list_add_string(property, name, name)
        end
    end
    return properties
end

function script_update(settings)
    obs.timer_remove(poll)
    source_descriptors = {}
    close_http()
    local new_input = obs.obs_data_get_string(settings, "input") == "http" and "http" or "file"
    local new_path = obs.obs_data_get_string(settings, "path")
    local new_url = obs.obs_data_get_string(settings, "url"):match("^%s*(.-)%s*$")
    if new_input ~= input or new_path ~= path or new_url ~= url then
        input, path, url = new_input, new_path, new_url
        last_bytes, last_snapshot, last_parse_error = nil, nil, nil
        status["Markdown file"], status["Markdown feed"] = nil, nil
    end
    on_disconnect = obs.obs_data_get_string(settings, "on_disconnect")
    local used = {}
    for _, field in ipairs(fields) do
        local source = obs.obs_data_get_string(settings, field)
        if source ~= mapping[field] then status[field] = nil end
        mapping[field] = source
        if source ~= "" then
            if used[source] then
                report("Mapping", "Assign each Markdown field to a different Text source.")
                return
            end
            used[source] = true
        end
    end
    report("Mapping", nil)
    if not next(used) then return end
    if input == "http" then
        if url == "" then return end
        if not http_transport then
            local ok, transport = pcall(dofile, script_path() .. "zestage_http.lua")
            if ok then
                http_transport = transport
            else
                http_error = "Cannot load zestage_http.lua or its libcurl transport: " .. tostring(transport)
            end
        end
        if http_transport then http_client, http_error = http_transport.open(url) end
    elseif path == "" then
        return
    end
    local interval = math.max(50, math.min(5000, obs.obs_data_get_int(settings, "interval")))
    obs.timer_add(poll, interval)
end

function script_unload()
    obs.timer_remove(poll)
    close_http()
end
