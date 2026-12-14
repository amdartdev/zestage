-- LuaJIT/libcurl transport for OBS. Pump one transfer at a time from the OBS timer.
local ffi = require("ffi")
local jit = require("jit")

ffi.cdef[[
typedef struct {
    int msg;
    void *easy_handle;
    union { void *whatever; int result; } data;
} zestage_curl_message;

int curl_global_init(long flags);
void curl_global_cleanup(void);
void *curl_easy_init(void);
void curl_easy_cleanup(void *easy);
int curl_easy_setopt(void *easy, int option, ...);
int curl_easy_getinfo(void *easy, int info, ...);
void *curl_multi_init(void);
int curl_multi_cleanup(void *multi);
int curl_multi_add_handle(void *multi, void *easy);
int curl_multi_remove_handle(void *multi, void *easy);
int curl_multi_perform(void *multi, int *running);
zestage_curl_message *curl_multi_info_read(void *multi, int *remaining);
]]

local library_names = {
    Windows = {"libcurl", "libcurl-4", "curl"},
    OSX = {"/usr/lib/libcurl.4.dylib", "curl"},
    Linux = {"libcurl.so.4", "curl"},
}

local curl
for _, name in ipairs(library_names[ffi.os] or {"curl"}) do
    local ok, library = pcall(ffi.load, name)
    if ok then
        curl = library
        break
    end
end

local CURLOPT_URL, CURLOPT_PROXY, CURLOPT_WRITEFUNCTION = 10002, 10004, 20011
local CURLOPT_NOSIGNAL, CURLOPT_TIMEOUT_MS, CURLOPT_CONNECTTIMEOUT_MS = 99, 155, 156
local CURLINFO_RESPONSE_CODE, CURLMSG_DONE, CURL_GLOBAL_DEFAULT = 0x200002, 1, 3
local MAX_BYTES = 1024 * 1024

local Client = {}
Client.__index = Client

function Client:finish()
    curl.curl_multi_remove_handle(self.multi, self.easy)
    self.pending = false
end

function Client:poll()
    if not self.pending then
        self.chunks, self.size, self.too_large = {}, 0, false
        if curl.curl_multi_add_handle(self.multi, self.easy) ~= 0 then
            return 0, nil, "Cannot start Markdown HTTP request. Retrying."
        end
        self.pending = true
    end
    if curl.curl_multi_perform(self.multi, self.running) ~= 0 then
        self:finish()
        return 0, nil, "Cannot poll Markdown HTTP request. Retrying."
    end
    local message = curl.curl_multi_info_read(self.multi, self.remaining)
    if message == nil or message.msg ~= CURLMSG_DONE then return end

    local result = message.data.result
    local info_result = curl.curl_easy_getinfo(self.easy, CURLINFO_RESPONSE_CODE, self.response_code)
    self:finish()
    if self.too_large then
        return 0, nil, "Markdown HTTP response exceeded 1 MiB. Retrying."
    end
    if result ~= 0 or info_result ~= 0 then
        return 0, nil, "Cannot reach Markdown feed (curl " .. tonumber(result) .. "). Retrying."
    end
    return tonumber(self.response_code[0]), table.concat(self.chunks)
end

-- libcurl invokes Lua through the write callback from inside multi_perform.
jit.off(Client.poll)

function Client:close()
    if self.pending then self:finish() end
    if self.easy ~= nil then curl.curl_easy_cleanup(self.easy) end
    if self.multi ~= nil then curl.curl_multi_cleanup(self.multi) end
    if self.write ~= nil then self.write:free() end
    curl.curl_global_cleanup()
end

local function open(url)
    if not url:match("^https?://[^/%?#]+") or url:find("[%c%s]") then
        return nil, "Enter an HTTP or HTTPS URL for the Markdown feed."
    end
    if not curl then return nil, "The Markdown HTTP feed requires libcurl." end
    if curl.curl_global_init(CURL_GLOBAL_DEFAULT) ~= 0 then
        return nil, "Could not initialize libcurl for the Markdown feed."
    end

    local client = setmetatable({
        multi = curl.curl_multi_init(),
        easy = curl.curl_easy_init(),
        running = ffi.new("int[1]"),
        remaining = ffi.new("int[1]"),
        response_code = ffi.new("long[1]"),
    }, Client)
    if client.multi == nil or client.easy == nil then
        client:close()
        return nil, "Could not create a Markdown HTTP connection."
    end
    client.write = ffi.cast("size_t(*)(char *, size_t, size_t, void *)", function(data, size, count)
        local length = tonumber(size * count)
        client.size = client.size + length
        if client.size > MAX_BYTES then
            client.too_large = true
            return 0
        end
        client.chunks[#client.chunks + 1] = ffi.string(data, length)
        return length
    end)
    local options = {
        {CURLOPT_URL, url},
        {CURLOPT_PROXY, ""},
        {CURLOPT_WRITEFUNCTION, client.write},
        {CURLOPT_NOSIGNAL, ffi.new("long", 1)},
        {CURLOPT_TIMEOUT_MS, ffi.new("long", 1500)},
        {CURLOPT_CONNECTTIMEOUT_MS, ffi.new("long", 1000)},
    }
    for _, option in ipairs(options) do
        if curl.curl_easy_setopt(client.easy, option[1], option[2]) ~= 0 then
            client:close()
            return nil, "Could not configure the Markdown HTTP request."
        end
    end
    return client
end

return {open = open}
