--[[--
JSON over HTTP(S) to the LitLoop server, the way KOReader's exporter
plugin does it: LuaSocket with socketutil's short timeouts.

Api.request returns `status, data, err`: the HTTP status and the decoded
JSON body, or nil and an error message when there was no response.
]]

local http = require("socket.http")
local ltn12 = require("ltn12")
local logger = require("logger")
local rapidjson = require("rapidjson")
local socket = require("socket")
local socketutil = require("socketutil")

local Config = require("litloop_config")

local Api = {}

-- Percent-encodes a URL path segment (book ids are checksums, but be safe).
function Api.escape(segment)
    return (tostring(segment):gsub("[^%w%-%._~]", function(char)
        return string.format("%%%02X", string.byte(char))
    end))
end

function Api.request(base_url, method, path, body, token)
    local body_json
    if body ~= nil then
        local ok, encoded = pcall(rapidjson.encode, body)
        if not ok or not encoded then
            return nil, nil, "could not encode request: " .. tostring(encoded)
        end
        body_json = encoded
    end

    local sink = {}
    local headers = {
        ["Accept"] = "application/json",
        ["User-Agent"] = socketutil.USER_AGENT,
    }
    if body_json then
        headers["Content-Type"] = "application/json"
        headers["Content-Length"] = tostring(#body_json)
    end
    if token then
        headers["Authorization"] = "Bearer " .. token
    end

    socketutil:set_timeout(Config.BLOCK_TIMEOUT, Config.TOTAL_TIMEOUT)
    local ok, code, _, status = pcall(function()
        return socket.skip(1, http.request{
            url = base_url .. path,
            method = method,
            headers = headers,
            source = body_json and ltn12.source.string(body_json) or nil,
            sink = socketutil.table_sink(sink),
        })
    end)
    socketutil:reset_timeout()

    if not ok then
        logger.warn("LitLoop:", method, path, "raised:", code)
        return nil, nil, tostring(code)
    end
    if type(code) ~= "number" then
        -- LuaSocket's error string ("timeout", "connection refused", ...)
        logger.warn("LitLoop:", method, path, "failed:", code, status)
        return nil, nil, tostring(code or status or "network error")
    end

    local data
    local text = table.concat(sink)
    if text ~= "" then
        local decoded_ok, decoded = pcall(rapidjson.decode, text)
        if decoded_ok and type(decoded) == "table" then
            data = decoded
        end
    end
    logger.dbg("LitLoop:", method, path, "->", code)
    return code, data, nil
end

return Api
