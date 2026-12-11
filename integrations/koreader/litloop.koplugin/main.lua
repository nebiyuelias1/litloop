--[[--
LitLoop: syncs reading progress and highlights to a LitLoop account.

* Link device: pairs this e-reader with an account (OAuth device flow): the
  member enters the code shown here at <server>/link on their phone.
* While reading: a progress snapshot when a book opens, the device sleeps and
  the book closes; the book's full highlight set when annotations change and
  on close. All are queued on disk (litloop_store) and sent on close, when
  Wi-Fi connects, and on Sync now (litloop_sync).

Every entry point runs inside pcall (`guard`): a bug here must never crash
or freeze the reader. Event handlers never return true, so other plugins
still see the events.

@module koplugin.litloop
]]

local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Font = require("ui/font")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local md5 = require("ffi/sha2").md5
local rapidjson = require("rapidjson")
local T = require("ffi/util").template
local _ = require("gettext")

local Api = require("litloop_api")
local Config = require("litloop_config")
local Store = require("litloop_store")
local Sync = require("litloop_sync")

local LitLoop = WidgetContainer:extend{
    name = "litloop",
    -- Also in the file manager, for linking and Sync now; capture needs a document.
    is_doc_only = false,
}

local function guard(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        logger.warn("LitLoop:", label, "failed:", err)
    end
end

local function notify(text, timeout)
    UIManager:show(InfoMessage:new{ text = text, timeout = timeout })
end

local function relinkMessage()
    notify(_("LitLoop no longer accepts this device (it may have been unlinked from your account).\n\nLink it again from Tools → LitLoop."))
end

function LitLoop:init()
    guard("init", function()
        Sync.on_unauthorized = relinkMessage
        self.ui.menu:registerToMainMenu(self)
    end)
end

-- Menu -----------------------------------------------------------------------

function LitLoop:addToMainMenu(menu_items)
    menu_items.litloop = {
        text = _("LitLoop"),
        sorting_hint = "tools",
        sub_item_table = {
            {
                text_func = function()
                    return Store:isLinked() and _("Link device again") or _("Link device")
                end,
                callback = function()
                    guard("link", self.startLinking, self)
                end,
            },
            {
                text = _("Sync now"),
                enabled_func = function() return Store:isLinked() end,
                callback = function()
                    guard("sync now", self.syncNow, self)
                end,
            },
            {
                text = _("Status"),
                keep_menu_open = true,
                callback = function()
                    guard("status", self.showStatus, self)
                end,
            },
            {
                text = _("Unlink"),
                enabled_func = function() return Store:isLinked() end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    guard("unlink", self.confirmUnlink, self, touchmenu_instance)
                end,
                separator = true,
            },
            {
                text = _("Server address"),
                keep_menu_open = true,
                callback = function()
                    guard("server address", self.editServer, self)
                end,
            },
        },
    }
end

function LitLoop:syncNow()
    NetworkMgr:runWhenOnline(function()
        guard("sync now", function()
            local result = Sync.flush()
            if result.unauthorized then return end -- relinkMessage already shown
            if result.ok then
                notify(T(_("Synced %1 progress updates and highlights for %2 books."), result.events, result.books), 3)
            else
                notify(T(_("Sync didn't finish: %1\n\nWhat's left is kept and will be sent later."), result.error or "?"))
            end
        end)
    end)
end

function LitLoop:showStatus()
    local events, books = Store:counts()
    local last_sync = Store:get("last_sync")
    local lines = {
        Store:isLinked()
            and T(_("Linked since %1"), os.date("%Y-%m-%d %H:%M", Store:get("linked_at") or os.time()))
            or _("Not linked"),
        T(_("Waiting to sync: %1 progress updates, highlights for %2 books"), events, books),
        T(_("Last sync: %1"), last_sync and os.date("%Y-%m-%d %H:%M", last_sync) or _("never")),
    }
    if Store:get("last_error") then
        table.insert(lines, T(_("Last problem: %1"), Store:get("last_error")))
    end
    table.insert(lines, T(_("Server: %1"), Store:baseUrl()))
    notify(table.concat(lines, "\n"))
end

function LitLoop:confirmUnlink(touchmenu_instance)
    UIManager:show(ConfirmBox:new{
        text = _("Unlink this device from LitLoop?\n\nProgress and highlights not yet synced will be discarded. To revoke it on the server too, unlink it under Settings → Linked devices on LitLoop."),
        ok_text = _("Unlink"),
        ok_callback = function()
            guard("unlink", function()
                Store:set("token", nil)
                Store:set("linked_at", nil)
                Store:clearQueue()
                if touchmenu_instance then touchmenu_instance:updateItems() end
                notify(_("Unlinked from LitLoop."), 3)
            end)
        end,
    })
end

function LitLoop:editServer()
    local dialog
    dialog = InputDialog:new{
        title = _("LitLoop server address"),
        input = Store:get("base_url") or "",
        input_hint = Config.BASE_URL,
        description = _("Leave empty for the default. For development, e.g. http://192.168.1.10:3000"),
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function() UIManager:close(dialog) end,
                },
                {
                    text = _("Save"),
                    is_enter_default = true,
                    callback = function()
                        guard("save server", function()
                            local url = dialog:getInputText():gsub("^%s+", ""):gsub("%s+$", "")
                            Store:set("base_url", url ~= "" and url or nil)
                            UIManager:close(dialog)
                        end)
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- Linking (RFC 8628 device flow) ---------------------------------------------

local function deviceName()
    local model = Device.model and tostring(Device.model):gsub("_", " ") or "e-reader"
    return T("KOReader (%1)", model)
end

function LitLoop:startLinking()
    NetworkMgr:runWhenOnline(function()
        guard("start linking", self._requestPairing, self)
    end)
end

function LitLoop:_requestPairing()
    self:cancelLinking()
    local code, data, err = Api.request(Store:baseUrl(), "POST", "/api/v1/device/pairings", { device_name = deviceName() })
    if code ~= 200 or type(data) ~= "table" or type(data.device_code) ~= "string" then
        notify(T(_("Couldn't start linking: %1"), err or (data and data.error) or ("HTTP " .. tostring(code))))
        return
    end

    self.pairing = {
        device_code = data.device_code,
        interval = tonumber(data.interval) or 5,
        expires_at = os.time() + (tonumber(data.expires_in) or 600),
    }
    self.pairing_dialog = InfoMessage:new{
        text = T(_("On your phone, open\n\n%1\n\nand enter this code:\n\n%2\n\n(Tap to cancel.)"),
            data.verification_url or (Store:baseUrl() .. "/link"), data.user_code or "?"),
        face = Font:getFace("infofont", 26),
        alignment = "center",
        show_icon = false,
        dismiss_callback = function()
            self.pairing_dialog = nil
            self:cancelLinking()
        end,
    }
    UIManager:show(self.pairing_dialog)
    self:schedulePoll(self.pairing.interval)
end

function LitLoop:schedulePoll(delay)
    if not self.poll_task then
        self.poll_task = function()
            guard("poll", self._poll, self)
        end
    end
    UIManager:unschedule(self.poll_task)
    UIManager:scheduleIn(delay, self.poll_task)
end

function LitLoop:cancelLinking()
    self.pairing = nil
    if self.poll_task then
        UIManager:unschedule(self.poll_task)
    end
end

function LitLoop:_finishLinking(message)
    self:cancelLinking()
    if self.pairing_dialog then
        local dialog = self.pairing_dialog
        self.pairing_dialog = nil
        dialog.dismiss_callback = nil
        UIManager:close(dialog)
    end
    if message then notify(message) end
end

function LitLoop:_poll()
    local pairing = self.pairing
    if not pairing then return end
    if os.time() >= pairing.expires_at then
        self:_finishLinking(_("The code expired. Choose Link device to get a new one."))
        return
    end

    local code, data = Api.request(Store:baseUrl(), "POST", "/api/v1/device/token", { device_code = pairing.device_code })
    if self.pairing ~= pairing then return end -- cancelled meanwhile

    local error_code = type(data) == "table" and data.error
    if code == 200 and type(data) == "table" and type(data.access_token) == "string" then
        Store:set("token", data.access_token)
        Store:set("linked_at", os.time())
        Store:set("last_error", nil)
        self:_finishLinking(_("Linked to LitLoop. Your reading will sync from now on."))
        UIManager:scheduleIn(2, function() guard("first sync", Sync.flush) end)
    elseif error_code == "authorization_pending" then
        self:schedulePoll(pairing.interval)
    elseif error_code == "slow_down" or code == 429 then
        pairing.interval = pairing.interval + 5
        self:schedulePoll(pairing.interval)
    elseif error_code == "expired_token" then
        self:_finishLinking(_("The code expired. Choose Link device to get a new one."))
    elseif error_code == "access_denied" then
        self:_finishLinking(_("Linking was denied on LitLoop."))
    elseif code == nil or code >= 500 then
        -- Network trouble or a server hiccup: keep trying until the code expires.
        self:schedulePoll(pairing.interval)
    else
        self:_finishLinking(T(_("Linking failed: %1"), error_code or ("HTTP " .. tostring(code))))
    end
end

-- Capture --------------------------------------------------------------------

function LitLoop:bookId()
    local doc_settings = self.ui and self.ui.doc_settings
    return doc_settings and doc_settings:readSetting("partial_md5_checksum")
end

function LitLoop:bookMetadata()
    local props = self.ui.doc_props or {}
    local authors = props.authors
    if type(authors) == "string" then
        authors = authors:gsub("\n", ", ")
    end
    return {
        id = self:bookId(),
        title = props.display_title or props.title,
        authors = authors,
        series = props.series,
        series_index = tonumber(props.series_index),
        language = props.language,
    }
end

-- As KOSync does: paging documents (PDF, DjVu, CBZ) vs. rolling ones (EPUB...).
function LitLoop:lastPercent(page, total)
    local ui = self.ui
    local ok, percent = pcall(function()
        if ui.document.info and ui.document.info.has_pages then
            return ui.paging:getLastPercent()
        end
        return ui.rolling:getLastPercent()
    end)
    if ok and type(percent) == "number" then return percent end
    if page and total and total > 0 then return page / total end
end

function LitLoop:snapshot(kind)
    if not (self.ui and self.ui.document) or not Store:isLinked() then return end
    local book = self:bookMetadata()
    if not book.id then return end

    local page = self.ui:getCurrentPage()
    local total = self.ui.document:getPageCount()
    local now = os.time()
    Store:pushEvent{
        client_id = Store:nextClientId(now),
        event = kind,
        book = book,
        page = page,
        total_pages = total,
        percent = self:lastPercent(page, total),
        occurred_at = now,
    }
end

-- The book's highlights as the server wants them, from the current
-- annotations API, or from the older bookmarks one. nil when neither is
-- there: sending an empty set would delete every highlight on the server.
function LitLoop:collectHighlights()
    local highlights = {}
    local annotation = self.ui.annotation
    if annotation and type(annotation.annotations) == "table" then
        for _, item in ipairs(annotation.annotations) do
            -- Page bookmarks have no drawer; only highlights (with or without a note) go.
            if item.drawer and item.datetime then
                table.insert(highlights, {
                    created = item.datetime,
                    text = item.text,
                    note = item.note,
                    chapter = item.chapter,
                    page = item.pageno or (type(item.page) == "number" and item.page or nil),
                    color = item.color,
                })
            end
        end
        return highlights
    end

    local bookmark = self.ui.bookmark
    if bookmark and type(bookmark.bookmarks) == "table" then
        local document = self.ui.document
        for _, bm in ipairs(bookmark.bookmarks) do
            if bm.highlighted and bm.datetime then
                -- Old versions: `notes` holds the highlighted text; `text` the
                -- member's note, or an auto-text ending in the timestamp.
                local note = bm.text
                if note == bm.notes or (type(note) == "string" and note:match("%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d$")) then
                    note = nil
                end
                local page = type(bm.page) == "number" and bm.page or nil
                if not page and type(bm.page) == "string" and document.getPageFromXPointer then
                    local ok, number = pcall(document.getPageFromXPointer, document, bm.page)
                    if ok then page = number end
                end
                table.insert(highlights, {
                    created = bm.datetime,
                    text = bm.notes,
                    note = note,
                    chapter = bm.chapter,
                    page = page,
                })
            end
        end
        return highlights
    end
end

function LitLoop:queueHighlights()
    if not (self.ui and self.ui.document) or not Store:isLinked() then return end
    local book_id = self:bookId()
    local highlights = book_id and self:collectHighlights()
    if not highlights then return end

    local ok, encoded = pcall(rapidjson.encode, rapidjson.array(highlights))
    local signature = ok and md5(encoded) or nil
    local queued = Store:highlightSets()[book_id]
    if signature and ((queued and queued.signature == signature)
            or (not queued and Store:sentSignature(book_id) == signature)) then
        return -- unchanged since it was last queued or sent
    end
    Store:putHighlights(book_id, { book = self:bookMetadata(), highlights = highlights, signature = signature })
end

-- Flushes later, off the event that asked for it, and only when already
-- online: closing a book or Wi-Fi connecting never waits on the network.
local function scheduleFlush(delay)
    UIManager:scheduleIn(delay, function()
        guard("flush", function()
            if not Store:isLinked() then return end
            local events, books = Store:counts()
            if events + books == 0 then return end
            if NetworkMgr:isOnline() then
                Sync.flush()
            end
        end)
    end)
end

-- Events ---------------------------------------------------------------------

function LitLoop:onReaderReady()
    guard("onReaderReady", self.snapshot, self, "open")
end

function LitLoop:onSuspend()
    -- Just queue: the device is going to sleep, and Wi-Fi with it.
    guard("onSuspend", self.snapshot, self, "suspend")
end

function LitLoop:onAnnotationsModified()
    guard("onAnnotationsModified", function()
        if not self.highlights_task then
            self.highlights_task = function()
                guard("queue highlights", self.queueHighlights, self)
            end
        end
        UIManager:unschedule(self.highlights_task)
        UIManager:scheduleIn(Config.HIGHLIGHTS_DEBOUNCE, self.highlights_task)
    end)
end

function LitLoop:onCloseDocument()
    guard("onCloseDocument", function()
        if self.highlights_task then
            UIManager:unschedule(self.highlights_task)
        end
        self:snapshot("close")
        self:queueHighlights()
        scheduleFlush(1)
    end)
end

function LitLoop:onNetworkConnected()
    guard("onNetworkConnected", scheduleFlush, 2)
end

function LitLoop:onCloseWidget()
    guard("onCloseWidget", function()
        if self.highlights_task then
            UIManager:unschedule(self.highlights_task)
        end
        self:cancelLinking()
    end)
end

return LitLoop
