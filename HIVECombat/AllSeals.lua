-- AllSeals.lua: every seal hit a card.
-- Every seal hit of a paladin that surely is the active seal's own gets a card at the target, not only
-- releases of stored copies (Detect.lua, SingleSeal: in doubt none); a release's card carries Unsealed
-- Wrath's icon in its corner (Detect.lua Publish, Display.lua).
-- A setting on the Seals page ("Show all seal procs", db.allSeals), on for new installations; a saved
-- choice stays. Off, or without this file, the addon shows releases of stored copies only, unmarked,
-- as up to 0.17.1. Asked at every card, so that a switch works at once, with no /reload.
local _, ns = ...

function ns.AllSealsOn()
    local db = ns.db
    -- Settings not yet loaded (or a test without them): the default, on.
    return not (type(db) == "table" and rawget(db, "allSeals") == false)
end
