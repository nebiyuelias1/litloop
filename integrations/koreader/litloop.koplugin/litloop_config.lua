-- LitLoop plugin configuration.
return {
    -- The LitLoop server. Override it on the device for local development:
    -- Tools → LitLoop → Server address (stored in litloop.lua).
    BASE_URL = "https://litloop.club",
    -- Seconds. Short, so a bad connection never stalls the reader for long.
    BLOCK_TIMEOUT = 5,
    TOTAL_TIMEOUT = 15,
    -- The server accepts at most 100 events per request.
    EVENTS_PER_BATCH = 100,
    -- Oldest events are dropped beyond this, so an unsynced device can't fill its storage.
    MAX_QUEUED_EVENTS = 5000,
    -- Wait this long after the last highlight change before queuing the book's set.
    HIGHLIGHTS_DEBOUNCE = 3,
}
