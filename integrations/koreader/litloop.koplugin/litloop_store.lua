--[[--
Persistent state for the LitLoop plugin, in two LuaSettings files under
KOReader's settings directory:

* litloop.lua: the access token, server override, device id, last sync.
* litloop_queue.lua: what still has to be sent. Progress events (a list) and
  highlights (one full set per book; a newer set replaces an older one).

Nothing is removed from the queue until the server answered 2xx.
]]

local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local logger = require("logger")
local md5 = require("ffi/sha2").md5

local Config = require("litloop_config")

local Store = {}

local function settingsPath(name)
    return DataStorage:getSettingsDir() .. "/" .. name
end

function Store:settings()
    if not self._settings then
        self._settings = LuaSettings:open(settingsPath("litloop.lua"))
    end
    return self._settings
end

function Store:queue()
    if not self._queue then
        self._queue = LuaSettings:open(settingsPath("litloop_queue.lua"))
    end
    return self._queue
end

function Store:get(key)
    return self:settings():readSetting(key)
end

function Store:set(key, value)
    local settings = self:settings()
    if value == nil then
        settings:delSetting(key)
    else
        settings:saveSetting(key, value)
    end
    settings:flush()
end

function Store:token()
    return self:get("token")
end

function Store:isLinked()
    return self:token() ~= nil
end

function Store:baseUrl()
    local url = self:get("base_url")
    if type(url) ~= "string" or url == "" then
        url = Config.BASE_URL
    end
    return (url:gsub("/+$", ""))
end

-- A random id for this device, made once; prefixes every event's client_id.
function Store:deviceId()
    local id = self:get("device_id")
    if not id then
        local seed = tostring(os.time()) .. tostring(math.random()) .. tostring({})
            .. tostring(G_reader_settings and G_reader_settings:readSetting("device_id") or "")
        id = md5(seed):sub(1, 16)
        self:set("device_id", id)
    end
    return id
end

-- Unique per event, and stable once queued (it is stored with the event),
-- so the server can tell a resent event from a new one.
function Store:nextClientId(occurred_at)
    local seq = (self:get("seq") or 0) + 1
    self:set("seq", seq)
    return string.format("%s-%d-%d", self:deviceId(), occurred_at, seq)
end

-- Events --------------------------------------------------------------------

function Store:events()
    return self:queue():readSetting("events") or {}
end

function Store:pushEvent(event)
    local events = self:events()
    table.insert(events, event)
    local dropped = 0
    while #events > Config.MAX_QUEUED_EVENTS do
        table.remove(events, 1)
        dropped = dropped + 1
    end
    if dropped > 0 then
        logger.warn("LitLoop: queue full, dropped", dropped, "oldest events")
    end
    self:queue():saveSetting("events", events)
    self:queue():flush()
end

function Store:peekEvents(limit)
    local batch = {}
    for i, event in ipairs(self:events()) do
        if i > limit then break end
        table.insert(batch, event)
    end
    return batch
end

-- Removes the given events (matched on client_id): the ones the server took.
function Store:removeEvents(sent)
    local ids = {}
    for _, event in ipairs(sent) do
        ids[event.client_id] = true
    end
    local remaining = {}
    for _, event in ipairs(self:events()) do
        if not ids[event.client_id] then
            table.insert(remaining, event)
        end
    end
    self:queue():saveSetting("events", remaining)
    self:queue():flush()
end

-- Highlights ----------------------------------------------------------------

function Store:highlightSets()
    return self:queue():readSetting("highlights") or {}
end

-- `entry` = { book = {...}, highlights = {...}, signature = "..." }
function Store:putHighlights(book_id, entry)
    local sets = self:highlightSets()
    entry.queued_at = os.time()
    entry.version = (self:get("hl_version") or 0) + 1
    self:set("hl_version", entry.version)
    sets[book_id] = entry
    self:queue():saveSetting("highlights", sets)
    self:queue():flush()
end

-- Only if it wasn't replaced by a newer set while the request was in flight.
function Store:removeHighlights(book_id, version)
    local sets = self:highlightSets()
    if sets[book_id] and sets[book_id].version == version then
        sets[book_id] = nil
        self:queue():saveSetting("highlights", sets)
        self:queue():flush()
    end
end

-- The signature of the last set the server took, per book, so an unchanged
-- set isn't sent again on every close.
function Store:sentSignature(book_id)
    local sent = self:get("hl_sent") or {}
    return sent[book_id]
end

function Store:setSentSignature(book_id, signature)
    local sent = self:get("hl_sent") or {}
    sent[book_id] = signature
    self:set("hl_sent", sent)
end

function Store:counts()
    local books = 0
    for _ in pairs(self:highlightSets()) do
        books = books + 1
    end
    return #self:events(), books
end

function Store:clearQueue()
    local queue = self:queue()
    queue:delSetting("events")
    queue:delSetting("highlights")
    queue:flush()
    self:set("hl_sent", nil)
end

return Store
