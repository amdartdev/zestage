-- Pure Lua 5.1 parser. See docs/MARKDOWN_SNAPSHOT_FORMAT.md.
local parser = {}

local entities = {["&amp;"] = "&", ["&lt;"] = "<", ["&gt;"] = ">"}

local function valid_utf8(bytes)
    local offset = 1
    while offset <= #bytes do
        local first = bytes:byte(offset)
        local remaining, second_min, second_max = 0, 0x80, 0xBF
        if first >= 0xC2 and first <= 0xDF then
            remaining = 1
        elseif first >= 0xE0 and first <= 0xEF then
            remaining = 2
            if first == 0xE0 then second_min = 0xA0 end
            if first == 0xED then second_max = 0x9F end
        elseif first >= 0xF0 and first <= 0xF4 then
            remaining = 3
            if first == 0xF0 then second_min = 0x90 end
            if first == 0xF4 then second_max = 0x8F end
        elseif first >= 0x80 then
            return false
        end
        for index = 1, remaining do
            local continuation = bytes:byte(offset + index)
            local minimum = index == 1 and second_min or 0x80
            local maximum = index == 1 and second_max or 0xBF
            if not continuation or continuation < minimum or continuation > maximum then
                return false
            end
        end
        offset = offset + remaining + 1
    end
    return true
end

local function read_section(bytes, offset, name)
    local opening = "<" .. name .. ">"
    local closing = "</" .. name .. ">"
    if bytes:sub(offset, offset + #opening - 1) ~= opening then return nil end
    local start = offset + #opening
    local finish, last = bytes:find(closing, start, true)
    if not finish then return nil end
    return bytes:sub(start, finish - 1), last + 1
end

local function after_line_break(bytes, offset)
    if bytes:sub(offset, offset + 1) == "\r\n" then return offset + 2 end
    if bytes:sub(offset, offset) == "\n" then return offset + 1 end
end

local function decode(value)
    if value:find("[<>%z]") then return nil end
    local valid = true
    local decoded = value:gsub("&[a-z]*;?", function(entity)
        local character = entities[entity]
        if not character then valid = false end
        return character
    end)
    if valid then return decoded end
end

-- Returns a table (type is nil for legacy input), or nil and a stable error code.
function parser.parse(bytes)
    if type(bytes) ~= "string" then return nil, "invalid_input" end
    if not valid_utf8(bytes) then return nil, "invalid_utf8" end

    local snapshot, offset = {}, 1
    if bytes:sub(1, 6) == "<type>" then
        local value, next_offset = read_section(bytes, offset, "type")
        if value ~= "lyrics" and value ~= "bible" then return nil, "invalid_type" end
        snapshot.type = value
        offset = after_line_break(bytes, next_offset)
        if not offset then return nil, "invalid_structure" end
    end
    for _, name in ipairs({"header", "body", "footer"}) do
        local value, next_offset = read_section(bytes, offset, name)
        if not value then return nil, "invalid_structure" end
        snapshot[name] = decode(value)
        if not snapshot[name] then return nil, "invalid_text" end
        offset = after_line_break(bytes, next_offset)
        if name ~= "footer" and not offset then return nil, "invalid_structure" end
        offset = offset or next_offset
    end
    if offset ~= #bytes + 1 then return nil, "invalid_structure" end
    return snapshot
end

return parser
