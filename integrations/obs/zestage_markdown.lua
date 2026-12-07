local obs = obslua
local parser = dofile(script_path() .. "zestage_snapshot.lua")
local fields = {"header", "body", "footer"}
local file_mode_keys = {text_gdiplus = "read_from_file", text_ft2_source = "from_file"}
local path = ""
local mapping = {}
local status = {}
local last_bytes, last_snapshot, last_parse_error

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

local function read_snapshot()
    local file = io.open(path, "rb")
    if not file then return nil, "Cannot open Markdown file. Retrying." end
    local bytes = file:read("*a")
    file:close()
    if not bytes then return nil, "Cannot read Markdown file. Retrying." end
    if bytes ~= last_bytes then
        last_bytes = bytes
        last_snapshot, last_parse_error = parser.parse(bytes)
    end
    if last_parse_error then
        return nil, "Markdown snapshot rejected (" .. last_parse_error .. "). Retrying."
    end
    return last_snapshot
end

local function update_source(name, value)
    local source = obs.obs_get_source_by_name(name)
    if not source then return "Text source unavailable: " .. name end

    local problem
    local file_mode = file_mode_keys[obs.obs_source_get_unversioned_id(source)]
    if file_mode then
        local settings = obs.obs_source_get_settings(source)
        if obs.obs_data_get_bool(settings, file_mode) then
            problem = "Turn off Read from file for text source: " .. name
        elseif obs.obs_data_get_string(settings, "text") ~= value then
            obs.obs_data_set_string(settings, "text", value)
            obs.obs_source_update(source, settings)
        end
        obs.obs_data_release(settings)
    else
        problem = "Choose an OBS Text source for: " .. name
    end
    obs.obs_source_release(source)
    return problem
end

local function poll()
    local snapshot, problem = read_snapshot()
    report("Markdown file", problem)
    if not snapshot then return end
    for _, field in ipairs(fields) do
        local source = mapping[field]
        if source ~= "" then report(field, update_source(source, snapshot[field])) end
    end
end

function script_description()
    return "Display Zestage's live Markdown header, body, and footer in OBS Text sources."
end

function script_defaults(settings)
    obs.obs_data_set_default_int(settings, "interval", 250)
end

function script_properties()
    local properties = obs.obs_properties_create()
    obs.obs_properties_add_path(properties, "path", "Zestage Markdown file",
        obs.OBS_PATH_FILE, "Markdown (*.md)", nil)
    obs.obs_properties_add_int(properties, "interval", "Poll interval (ms)", 50, 5000, 50)
    local names = {}
    local sources = obs.obs_enum_sources()
    if sources then
        for _, source in ipairs(sources) do
            if file_mode_keys[obs.obs_source_get_unversioned_id(source)] then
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
    local new_path = obs.obs_data_get_string(settings, "path")
    if new_path ~= path then
        path = new_path
        last_bytes, last_snapshot, last_parse_error = nil, nil, nil
        status["Markdown file"] = nil
    end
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
    if path ~= "" and next(used) then
        local interval = math.max(50, math.min(5000, obs.obs_data_get_int(settings, "interval")))
        obs.timer_add(poll, interval)
    end
end

function script_unload()
    obs.timer_remove(poll)
end
