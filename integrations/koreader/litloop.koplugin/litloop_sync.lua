--[[--
Sends the queue (litloop_store) to the server: events in batches of up to
100, then each book's highlight set. Items leave the queue only after a 2xx.

Module-level rather than part of the plugin instance, so a flush scheduled
while closing a book still runs after the reader is gone.
]]

local logger = require("logger")
local rapidjson = require("rapidjson")

local Api = require("litloop_api")
local Config = require("litloop_config")
local Store = require("litloop_store")

local Sync = {
    running = false,
    -- Called with no arguments when the server rejects the token (401).
    on_unauthorized = nil,
}

local function is2xx(code)
    return type(code) == "number" and code >= 200 and code < 300
end

local function describe(code, data, err)
    if err then return err end
    if type(data) == "table" and type(data.error) == "string" then
        return string.format("HTTP %d (%s)", code, data.error)
    end
    return string.format("HTTP %s", tostring(code))
end

-- Returns { ok = bool, events = n, books = n, error = string?, unauthorized = bool? }
function Sync._flush(token)
    local base = Store:baseUrl()
    local result = { ok = true, events = 0, books = 0 }

    while true do
        local batch = Store:peekEvents(Config.EVENTS_PER_BATCH)
        if #batch == 0 then break end
        local code, data, err = Api.request(base, "POST", "/api/v1/reading/events",
            { events = rapidjson.array(batch) }, token)
        if code == 401 then
            result.ok, result.unauthorized = false, true
            return result
        end
        if not is2xx(code) then
            result.ok, result.error = false, describe(code, data, err)
            return result
        end
        if type(data) == "table" and type(data.rejected) == "table" and #data.rejected > 0 then
            logger.warn("LitLoop: server rejected", #data.rejected, "events")
        end
        Store:removeEvents(batch)
        result.events = result.events + #batch
    end

    for book_id, entry in pairs(Store:highlightSets()) do
        local code, data, err = Api.request(base, "PUT",
            "/api/v1/reading/books/" .. Api.escape(book_id) .. "/highlights",
            { book = entry.book, highlights = rapidjson.array(entry.highlights or {}) }, token)
        if code == 401 then
            result.ok, result.unauthorized = false, true
            return result
        end
        if is2xx(code) then
            Store:removeHighlights(book_id, entry.version)
            Store:setSentSignature(book_id, entry.signature)
            result.books = result.books + 1
        else
            -- Keep it for next time; carry on with the other books.
            result.ok, result.error = false, describe(code, data, err)
            if not code then break end -- offline: the rest would fail too
        end
    end

    return result
end

-- Flushes the queue if linked and not already flushing. Never raises.
function Sync.flush()
    if Sync.running then
        return { ok = false, error = "already syncing" }
    end
    local token = Store:token()
    if not token then
        return { ok = false, error = "not linked" }
    end

    Sync.running = true
    local ok, result = pcall(Sync._flush, token)
    Sync.running = false

    if not ok then
        logger.warn("LitLoop: sync failed:", result)
        result = { ok = false, error = tostring(result) }
    end
    if result.unauthorized then
        logger.warn("LitLoop: token rejected; unlinking")
        Store:set("token", nil)
        if Sync.on_unauthorized then
            pcall(Sync.on_unauthorized)
        end
    elseif result.ok then
        Store:set("last_sync", os.time())
        Store:set("last_error", nil)
    else
        Store:set("last_error", result.error)
    end
    logger.info("LitLoop: sync", result.ok and "ok" or "incomplete", "events:", result.events, "books:", result.books)
    return result
end

return Sync
