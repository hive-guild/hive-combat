-- PullLightCard.lua: RAN A RED, the pull light's card (PullLight.lua): the pull an own attack starts, the card at
-- the target with its lines, the speed camera's flash and the card's preview on the options page.
--
-- Split off from PullLight.lua: that file's main chunk is near Lua 5.1's limit of 200 locals,
-- one more and the addon would not load. The light hands over what both use through ns.PullLight (PL.share, the
-- conditions, the light's copies); what was a local of the light is asked for there: its plain red (PL.plain),
-- whether it stands (PL.ShownNow) and its blink (PL.Blink).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local PL = ns.PullLight
if not (S and PL and PL.share) then return end
local Plain = ns.Plain
local L = ns.L
local m = PL.module
local sh = PL.share
local Db, Locked, Read, ManaUnder, Gate = sh.Db, sh.Locked, sh.Read, sh.ManaUnder, sh.Gate
local Lamp = sh.Lamp
local ORDER, STATE_COLOR = sh.ORDER, sh.STATE_COLOR
local conditions, light = PL.conditions, PL.light
local UI = ns.UI

-- Optional quips about the pull, picked at random: { english, german }.
local german = (GetLocale and GetLocale() == "deDE") or false
local ROASTS = {
    mana = {
        { "Spirit Healer knows you by name.", "Der Geistheiler duzt dich schon." },
        { "Dry mana bar, full charge ahead.", "Manabalken leer, trotzdem Vollgas." },
        { "Enjoy the scenic corpse run back.", "Viel Spaß beim langen Geisterlauf." },
        { "Repair bill's going on your tab.", "Die Repkosten gehen auf dich." },
        { "No time for a drinking break.", "Keine Zeit für eine Trinkpause." },
        { "Red light was just a suggestion.", "Rot war wohl nur ein Vorschlag." },
        { "Running on hopes and zero mana.", "Läuft ab jetzt nur auf Hoffnung." },
        { "Big pull. Zero mana to back it up.", "Großer Pull, null Mana dahinter." },
        { "Blue bars are optional anyway.", "Blaue Balken sind eh nur Deko." },
        { "Hope you know the walk back.", "Kennst du den Weg vom Friedhof?" },
        { "Pulling dry is a bold strategy.", "Trocken pullen, mutige Taktik." },
        { "Red, amber, green. Picked the red.", "Grün, Gelb, Rot. Klar, nimm Rot." },
        { "Fresh wipe, coming right up.", "Frischer Wipe, kommt sofort." },
        { "Mana's gone. Mobs don't care.", "Mana alle. Den Mobs ist das egal." },
        { "Time to test your health potions.", "Guter Moment für alle Heiltränke." },
        { "Waiting for mana is overrated.", "Auf Mana warten wird überschätzt." },
        { "Floor tanking in three, two, one.", "Bodentanken in drei, zwei, eins." },
        { "Bold pull. Good luck up front.", "Starker Pull. Viel Glück da vorn." },
        { "The repair vendor thanks you.", "Der Rep-Händler freut sich schon." },
        { "Hope your cooldowns are all up.", "Hoffentlich sind alle CDs bereit." },
        { "Ready check? Never heard of it.", "Readycheck? Kostet nur Zeit." },
        { "Full pull. Empty mana bars.", "Voller Pull, leere Manabalken." },
    },
    dead = {
        { "Go join them on the floor.", "Bald liegst du direkt daneben." },
        { "Corpses don't cast many heals.", "Leichen casten erstaunlich wenig." },
        { "Healer's warming up your grave.", "Der Heiler hält dir ein Grab frei." },
        { "Did you even notice them die?", "Dass der Heiler tot ist, weißt du?" },
        { "Ghosts have a long cast time.", "Geister haben echt lange Castzeit." },
        { "Meet your healer at the graveyard.", "Treffpunkt Friedhof, ihr zwei." },
        { "One funeral wasn't enough?", "Eine Beerdigung war zu wenig?" },
    },
    offline = {
        { "Healer's out. Bold timing.", "Heiler ist off. Mutiges Timing." },
        { "Healer offline. Pull goes on.", "Heiler weg, Pull läuft weiter." },
        { "They'll relog straight to a wipe.", "Beim Relog steht schon der Wipe." },
        { "No healer online. Heal yourself.", "Heiler offline. Heil dich selbst." },
        { "Offline healers rarely crit.", "Offline-Heiler heilen eher dünn." },
    },
}
PL.ROASTS = ROASTS

local AMOUNT = { 1.00, 0.95, 0.84 }        -- the cards' amount colour (Display.lua), the line's
-- The card: the full banner (UI.Banner: 46 high, key, ink, the rule, edge 3 in ember, slot 34 with the
-- mini light, head 13, the reason as the meta 12 dim at the right, the line 18, the foot 2 running down with the card's
-- time). 360 wide at least, wider where its plain text wants it (head + reason, or the line, + room), so that a long
-- German healer's name never runs into the head. Opaque (copies over each other look as one).
local CARD_W, CARD_H = 360, 46
local CARD_HOLD, BLINK_FOR = 4.5, 3.0
-- The mini light in the banner's slot: the housing 20 x 32 at 7/1 of the slot, lamps 8 (bezel 12,
-- bloom 14) at whole middles 17 / 7, 17, 27.
local MINI_X, MINI_Y, MINI_W, MINI_H, MINI_CX, MINI_CY, MINI_STEP = 7, 1, 20, 32, 17, 7, 10
-- A pull: an own attack this long before the fight began. A swing may also come this long after (its event can
-- follow the fight's), a spell only a moment after (a taunt as another's pull lands is no pull of one's own).
local PULL_BEFORE, PULL_AFTER, CAST_AFTER = 1.2, 0.25, 0.05

-- ---------------------------------------------------------------------------------------------
-- RAN A RED: the card. Opaque copies behind the red conditions' gates; the plain one on top with its reason.
-- ---------------------------------------------------------------------------------------------
local ticket = { copies = {}, token = 0 }
PL.ticket = ticket

local function MiniLight(box)
    -- The card's icon: a small light, red lit, in the banner's slot (its key behind it).
    local housing = box:CreateTexture(nil, "BACKGROUND", nil, 1)
    housing:SetTexture(sh.HOUSING)
    housing:SetPoint("TOPLEFT", box, "TOPLEFT", MINI_X, -MINI_Y)
    housing:SetSize(MINI_W, MINI_H)
    for i, s in ipairs(ORDER) do
        Lamp(box, MINI_CX, MINI_CY + (i - 1) * MINI_STEP, 8, STATE_COLOR[s], s == "red")
    end
end

local function CardFace(parent)
    local f = UI.Banner(parent, { tone = "miss", w = CARD_W, pop = false })
    UI.Paint(f.ink, UI.COLOR.ink, 1)
    -- The slot holds the mini light, no icon (its key stays: the banner's box).
    f.icon:SetTexture(nil)
    MiniLight(f.iconBox)
    f.head:SetText("RAN A RED")
    UI.Tint(f.status, AMOUNT)
    -- Urgent: the edge pulses twice as the card comes (the pop is the card's frame's, PL.ticket / the preview).
    UI.AddPulse(f.edge, UI.MOTION.PULSES)
    -- The names the card's tests and its callers have known them by: the caption, the reason, the line.
    f.title, f.sub, f.main = f.head, f.meta, f.status
    return f
end
PL.CardFace = CardFace

-- The card's width from its plain texts (max(360, head + reason + room), or the line + room), even, the
-- same for every face given (copies over each other must cover each other), and the holder's with them.
local function FitCards(holder, faces)
    local w = CARD_W
    for _, face in ipairs(faces) do w = math.max(w, face:NaturalWidth(CARD_W)) end
    w = 2 * math.ceil(w / 2)
    for _, face in ipairs(faces) do face:SetSize(w, CARD_H) end
    if holder then holder:SetSize(w, CARD_H) end
    return w
end
PL.FitCards = FitCards

-- The foot runs down with the card's time: full as it comes, empty as it goes; its own OnUpdate while the
-- card stands (whole units, UI.Banner SetFoot).
local function OnFootUpdate(self, dt)
    if dt and dt > 0 then
        self.footAcc = (self.footAcc or 0) + dt
        if self.footAcc < 0.04 then return end
        self.footAcc = 0
    end
    local share = 1 - (ns.Now() - self.footAt) / math.max(0.1, self.footFor)
    if share <= 0 then share = 0; self:SetScript("OnUpdate", nil) end
    for _, face in ipairs(self.footFaces) do face:SetFoot(share) end
end

local function RunFoot(holder, faces, length)
    holder.footAt, holder.footFor, holder.footFaces, holder.footAcc = ns.Now(), length, faces, 0
    for _, face in ipairs(faces) do face:SetFoot(1) end
    holder:SetScript("OnUpdate", OnFootUpdate)
end

-- Arriving: the pop of the holder, the edge's two pulses of every face.
local function Arrive(holder, faces)
    UI.Arrive(holder, nil, true)
    for _, face in ipairs(faces) do
        local pulse = rawget(face.edge, "hpPulse")
        if pulse then pulse:Stop(); pulse:Play() end
    end
end

local function Ticket()
    if ticket.frame then return ticket.frame end
    if Locked() then return nil end
    local f = CreateFrame("Frame", "HIVECombatPullTicket", UIParent)
    -- As the messages stand (Display.lua): over the plates, and never off the screen.
    f:SetFrameStrata("DIALOG")
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:SetSize(CARD_W, CARD_H)
    f:Hide()
    -- The spot for messages without a nameplate made now, out of a fight (it is made where first asked for).
    if ns.AnchorStandIn then ns.AnchorStandIn(f, 4) end
    -- Arriving 1.08 to 1 in 0.12 s, going in 0.3 s.
    ticket.ag = UI.AddPop(f)
    UI.AddLeave(f)
    ticket.frame = f
    return f
end

-- The card's copies for the red conditions (made out of a fight, as the light's are).
-- The speed camera's flash: the whole screen white for a moment, then gone. One per card
-- copy, inside that copy's gates, so that the game decides as for the card; several copies at once flash a little
-- brighter (each adds its light), which is all the harm of it.
local FLASH_PEAK, FLASH_IN, FLASH_OUT = 0.55, 0.05, 0.40
local function Flash(parent)
    local fl = CreateFrame("Frame", nil, parent)
    fl:SetFrameStrata("FULLSCREEN_DIALOG")
    fl:SetAllPoints(UIParent)
    local white = fl:CreateTexture(nil, "OVERLAY")
    white:SetAllPoints(fl)
    white:SetColorTexture(1, 1, 1, 1)
    fl:SetAlpha(0)
    local ag = fl:CreateAnimationGroup()
    if ag.SetToFinalAlpha then ag:SetToFinalAlpha(true) end
    local up = ag:CreateAnimation("Alpha")
    up:SetFromAlpha(0); up:SetToAlpha(FLASH_PEAK); up:SetDuration(FLASH_IN); up:SetOrder(1)
    local down = ag:CreateAnimation("Alpha")
    down:SetFromAlpha(FLASH_PEAK); down:SetToAlpha(0); down:SetDuration(FLASH_OUT); down:SetOrder(2)
    if down.SetSmoothing then down:SetSmoothing("OUT") end
    fl.ag = ag
    return fl
end
PL.Flash = Flash

local function PlayFlash(fl)
    if not (fl and fl.ag) then return end
    fl.ag:Stop()
    fl.ag:Play()
    PL.flashes = (PL.flashes or 0) + 1
end

local function TicketCopies()
    local f = Ticket()
    if not f then return false end
    local taken = {}
    local function take(depth)
        for _, c in ipairs(ticket.copies) do
            if c.depth == depth and not taken[c] then taken[c] = true; return c end
        end
        if Locked() then return nil end
        local gates, parent = {}, f
        for i = 1, depth do
            local g = CreateFrame("Frame", nil, parent)
            g:SetAllPoints(f)
            g:SetAlpha(0)
            gates[i] = g
            parent = g
        end
        local face = CardFace(parent)
        face:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        local c = { gates = gates, face = face, depth = depth, flash = Flash(parent) }
        ticket.copies[#ticket.copies + 1] = c
        taken[c] = true
        return c
    end
    for _, cond in ipairs(conditions) do
        if cond.state == "red" then
            local depth = (cond.kind == "pair") and 2 or 1
            cond.card = take(depth)
            cond.blink = cond.copy and cond.copy.blink or nil
        end
    end
    -- The held answers of a copy no condition holds now: shut.
    for _, c in ipairs(light.copies.red) do
        if c.blink then
            local used = false
            for _, cond in ipairs(conditions) do if cond.copy == c then used = true end end
            if not used then for _, g in ipairs(c.blink.gates) do g:SetAlpha(0) end end
        end
    end
    for _, c in ipairs(ticket.copies) do
        if not taken[c] then for _, g in ipairs(c.gates) do g:SetAlpha(0) end end
        c.face:SetShown(taken[c] == true)
    end
    return true
end
PL.TicketCopies = TicketCopies

local function Pick(kind)
    local pool = ROASTS[kind] or ROASTS.mana
    local line = pool[math.random(1, #pool)]
    return german and line[2] or line[1]
end

-- The card made ready as the fight begins: the reason as it stood just before (auras turn secret
-- in a fight) and the game's answers of that moment in its gates; the
-- target's plate as it was. Shown a moment later only if the player's own attack began the fight.
local ready
local function Prepare()
    ready = nil
    if not TicketCopies() then return end
    local f = ticket.frame
    PL.BeginLook()
    local plain = PL.plain   -- the light's plain red as its last tick read it (PullLight.lua, ReadPlain)
    local snap = { red = plain.red == true, why = plain.why, name = plain.name }
    snap.line = Pick(snap.why or "mana")
    snap.anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor() or nil
    -- Which copy lies on top where several hold: the known reason, then a healer, then a pair
    -- of damage dealers; each its own level.
    local base, healer, pair = f:GetFrameLevel(), 0, 0
    for _, cond in ipairs(conditions) do
        local card = cond.card
        if card then
            local face = card.face
            face.main:SetText(snap.line)
            local level
            if cond.kind == "pair" then pair = pair + 1; level = base + 2 + pair * 2
            else healer = healer + 1; level = base + 120 + healer * 2 end
            -- The same answers into the card's gates and the blink's (asked once, handed to both, never read).
            local bg = cond.blink and cond.blink.gates or {}
            if cond.kind == "plain" then
                local key = "PULL_WHY_" .. (snap.why or "mana"):upper()
                face.sub:SetText((L[key] or "%s"):format(snap.name or "?"))
                level = base + 240
                card.gates[1]:SetAlpha(snap.red and 1 or 0)
                if bg[1] then bg[1]:SetAlpha(snap.red and 1 or 0) end
            elseif cond.kind == "pair" then
                face.sub:SetText(L.PULL_WHY_DPS)
                local a, b = ManaUnder(cond.a, cond.share), ManaUnder(cond.b, cond.share)
                Gate(card.gates[1], a); Gate(card.gates[2], b)
                if bg[1] then Gate(bg[1], a); Gate(bg[2], b) end
            else
                face.sub:SetText(L.PULL_WHY_MANA:format(cond.who and cond.who.name or "?"))
                local a = ManaUnder(cond.unit, cond.share)
                Gate(card.gates[1], a)
                if bg[1] then Gate(bg[1], a) end
            end
            face:SetFrameLevel(level)
        end
    end
    PL.EndLook()
    -- Every copy one width, from the plain texts just set (the line, the reasons with a healer's name read plainly).
    local faces = {}
    for _, cond in ipairs(conditions) do if cond.card then faces[#faces + 1] = cond.card.face end end
    ticket.w = FitCards(f, faces)
    ticket.faces = faces
    ready = snap
end

-- The target's plate captured as the fight began, while it still stands for that target (as Display.lua checks its
-- own: shown, the same unit token, the same unit).
local function PlateShown(plate) return plate:IsShown() end
local function PlateToken(plate) return plate.namePlateUnitToken end

local function CapturedPlate(captured)
    local plate = captured and captured.plate
    if not plate or captured.removed or (ns.AnchorInvalidated and ns.AnchorInvalidated(captured)) then return nil end
    local ok, shown = pcall(PlateShown, plate)
    if not (ok and Plain(shown) and shown == true) then return nil end
    if captured.unit then
        local okU, unit = pcall(PlateToken, plate)
        if not (okU and Plain(unit) and unit == captured.unit) then return nil end
        if captured.guid then
            local guid = Read(_G.UnitGUID, captured.unit)
            if guid ~= captured.guid then return nil end
        end
    end
    return plate
end

-- Where the card stands: at the pulled target's plate as the messages do (Display.lua), above the slots of three
-- damage cards of the same moment; without that plate (gone, never there) at the messages' spot
-- for no plate, as they would be.
local function Place(f, captured)
    local plate = CapturedPlate(captured)
    f:ClearAllPoints()
    if plate and ns.AnchorMessage and ns.AnchorMessage(f, 4, plate) then ticket.plate = plate; return end
    ticket.plate = nil
    if ns.AnchorStandIn then ns.AnchorStandIn(f, 4)
    elseif PL.root then f:SetPoint("LEFT", PL.root, "RIGHT", 12, 0) end
end

-- Each tick while the card stands: off a plate that went away (the target died, the plate was taken for another).
function PL.Follow()
    local f = ticket.frame
    if not (f and f:IsShown() and ticket.plate and ticket.captured) then return end
    if not CapturedPlate(ticket.captured) then Place(f, nil) end
end
function PL.CardShown()
    return ticket.frame ~= nil and ticket.frame:IsShown() == true
end

local function Roast()
    local snap = ready
    ready = nil
    local f = ticket.frame
    if not (snap and f) then return false end
    local known = snap.red
    local card = Db().pullRoast == true
    if card then PL.cards = PL.cards + 1 end
    ticket.captured = snap.anchor
    Place(f, snap.anchor)
    -- The messages' size: 360 x 46 at 100 %.
    f:SetScale(ns.MessageScale and ns.MessageScale() or math.max(0.5, tonumber(Db().scale) or 1))
    f:Show()
    local faces = ticket.faces or {}
    -- A flash may use the same secret alpha gates without showing any of the text.
    for _, face in ipairs(faces) do face:SetShown(card) end
    if card then
        Arrive(f, faces)
        RunFoot(f, faces, CARD_HOLD)
    else
        f:SetAlpha(1)
    end
    -- The flash of every copy a condition holds (their gates hold the game's answers of the fight's start).
    if Db().pullFlash ~= false then
        for _, cond in ipairs(conditions) do
            if cond.card then PlayFlash(cond.card.flash) end
        end
    end
    ticket.token = ticket.token + 1
    local mine = ticket.token
    -- Going: faded out over 0.3 s, then hidden (also where the client does not finish the fade).
    ns.After(CARD_HOLD, function() if ticket.token == mine and ticket.frame then UI.Leave(ticket.frame) end end)
    ns.After(CARD_HOLD + UI.MOTION.LEAVE, function()
        if ticket.token == mine and ticket.frame then ticket.frame:Hide() end
    end)
    local now = ns.Now()
    PL.Blink(now, BLINK_FOR, false)
    if card then PL.last = { at = now, known = known, why = snap.why or "mana check" } end
    S.Note(m, known and ("ran a red: " .. tostring(snap.why)) or "pull: card from the game's check")
    return true
end
PL.Roast = Roast

-- The card's preview (a button on the options page that goes through every case): a card
-- of its own, plain words, at the target's plate or the spot for messages without one; no point is counted, the
-- chosen sound plays where the real card would have it; the light's red lamp blinks.
local DEMO = { healer = { "dead", "offline", "mana" }, all = { "dead", "offline", "mana", "dps" } }
local DEMO_STEP = 2.6
local demo = { token = 0 }
local function CancelDemo()
    demo.token = demo.token + 1
    demo.case = nil
    if demo.frame then demo.frame:Hide() end
end
PL.CancelDemo = CancelDemo
local function DemoFrame()
    if demo.frame then return demo.frame end
    if Locked() then return nil end
    local f = CreateFrame("Frame", "HIVECombatPullTicketPreview", UIParent)
    f:SetFrameStrata("DIALOG")
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:SetSize(CARD_W, CARD_H)
    f.face = CardFace(f)
    f.face:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.flash = Flash(f)
    UI.AddPop(f)
    f:Hide()
    demo.frame = f
    return f
end

function PL.Demo()
    if Locked() then return false end
    local f = DemoFrame()
    if not f then return false end
    demo.token = demo.token + 1
    local mine = demo.token
    local name = L.PULL_ROLE_HEALER
    local cases = PL.UseDps() and DEMO.all or DEMO.healer
    local function Step(i)
        if demo.token ~= mine then return end
        if Locked() then CancelDemo(); return end
        local why = cases[i]
        if not why then f:Hide(); demo.case = nil; return end
        demo.case = why
        local face = f.face
        if why == "dps" then
            face.sub:SetText(L.PULL_WHY_DPS)
            face.main:SetText(Pick("mana"))
        elseif why == "mana" then
            face.sub:SetText(L.PULL_WHY_MANA:format(name))
            face.main:SetText(Pick("mana"))
        else
            face.sub:SetText(L["PULL_WHY_" .. why:upper()]:format(name))
            face.main:SetText(Pick(why))
            if Db().pullHorn ~= false then S.Sound("sndPull") end
        end
        -- Its width from the case's plain text before it is placed (a long German name widens it, never the head).
        demo.w = FitCards(f, { face })
        local plate = ns.TargetPlate and ns.TargetPlate()
        f:ClearAllPoints()
        if not (plate and ns.AnchorMessage and ns.AnchorMessage(f, 4, plate)) then
            if ns.AnchorStandIn then ns.AnchorStandIn(f, 4) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
        end
        f:SetScale(ns.MessageScale and ns.MessageScale() or 1)
        f:Show()
        Arrive(f, { face })
        RunFoot(f, { face }, DEMO_STEP)
        if Db().pullFlash ~= false then PlayFlash(f.flash) end
        local now = ns.Now()
        PL.Blink(now, 1.5, true)
        ns.After(DEMO_STEP, function() Step(i + 1) end)
    end
    Step(1)
    return true
end
PL.demo = demo

-- ---------------------------------------------------------------------------------------------
-- The pull: an own attack just before (or as) the fight begins. A swing, or a spell that is not plainly a helpful
-- one (Battle Shout a moment before another's pull is no pull of the tank's).
-- ---------------------------------------------------------------------------------------------
local lastCast, lastSwing, fightAt = -math.huge, -math.huge, nil

-- Spells that pull with no target of their own: by name, so that every rank counts.
local AREA_PULLS = { 26573, 6343, 1160, 1161, 99, 5209, 779 }   -- Consecration, Thunder Clap, Demoralizing Shout,
local areaNames                                              -- Challenging Shout, Demoralizing Roar, Challenging Roar, Swipe
local function AreaPull(id)
    -- Asked again while the client gave no name yet (names can come a moment after login).
    if not areaNames or next(areaNames) == nil then
        areaNames = {}
        for _, spell in ipairs(AREA_PULLS) do
            local name = Read(C_Spell and C_Spell.GetSpellName, spell)
            if type(name) == "string" then areaNames[name] = true end
        end
    end
    local name = Read(C_Spell and C_Spell.GetSpellName, id)
    return type(name) == "string" and areaNames[name] == true
end

-- An attack of the player's: a spell the game calls harmful, or one of those that pull around the player. A stance,
-- a form, a buff, a drink: none. A client that cannot say either way: counted, as before.
local attackCache, attackCacheFn = {}, nil
local function Attack(id)
    if not Plain(id) or type(id) ~= "number" then return false end
    local spell = C_Spell
    local hFn = spell and spell.IsSpellHarmful
    if hFn ~= attackCacheFn then attackCache, attackCacheFn = {}, hFn end
    local cached = attackCache[id]
    if cached ~= nil then return cached end
    local harmful = spell and Read(hFn, id)
    if harmful == true or AreaPull(id) then attackCache[id] = true; return true end
    local helpful = spell and Read(spell.IsSpellHelpful, id)
    local res = harmful == nil and helpful == nil
    if harmful ~= nil or helpful ~= nil then attackCache[id] = res end
    return res
end
PL.Attack = Attack
function PL.Helpful(id) return not Attack(id) end

local function HornEnabled()
    local db = Db()
    return db.pullHorn ~= false and db.sndPull ~= nil and db.sndPull ~= "none"
end

local function Watching()
    local db = Db()
    return db.pullLight ~= "off" and (db.pullRoast or db.pullFlash or HornEnabled())
end

function m.OnEvent(_, event, unit, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if (S.inCombat and not fightAt) or not Watching() then return end
        if Plain(unit) and unit ~= "player" then return end
        if Attack(spellID) then lastCast = ns.Now() end
    elseif event == "PLAYER_SWING" then
        if (S.inCombat and not fightAt) or not Watching() then return end
        lastSwing = ns.Now()
    end
end

-- ReadPlain records only a plain death/offline status. A horn never reads a mana
-- gate and does not depend on having a card frame available during lockdown.
local hornRed
local function Decide(started)
    if not fightAt or fightAt ~= started then return end
    local at = fightAt
    fightAt = nil
    -- PL.decided: the last fight start's decision with its reason, for /hc check (also in the notes).
    if not Watching() then
        ready = nil
        PL.decided = { at = ns.Now(), why = "alerts off" }
        S.Note(m, "pull: alerts off")
        return
    end
    -- Shown as the fight began (hidden in it by the setting or not): the card all the same.
    if not (PL.ShownNow() or PL.shownBefore) then
        ready = nil
        PL.decided = { at = ns.Now(), why = "light not shown" }
        S.Note(m, "pull: light not shown")
        return
    end
    local cast = lastCast >= at - PULL_BEFORE and lastCast <= at + CAST_AFTER
    local swing = lastSwing >= at - PULL_BEFORE and lastSwing <= at + PULL_AFTER
    if not (cast or swing) then
        ready = nil
        PL.decided = { at = ns.Now(), why = "not own pull" }
        S.Note(m, "fight without own pull")
        return
    end
    local sounded = hornRed and HornEnabled()
    if sounded then S.Sound("sndPull") end
    if not (Db().pullRoast or Db().pullFlash) then
        ready = nil
        PL.decided = { at = ns.Now(), why = sounded and "horn only" or "no plain red" }
        S.Note(m, "pull: " .. PL.decided.why)
        return
    end
    local wasReady = ready ~= nil
    if Roast() then
        PL.decided = { at = ns.Now(), why = (cast and "cast" or "swing") .. (Db().pullRoast and " pull: card" or " pull: flash") .. (hornRed and " red" or " gated") }
    else
        PL.decided = { at = ns.Now(), why = wasReady and "card frame missing" or "card not ready" }
        S.Note(m, "pull: " .. PL.decided.why)
    end
end

-- The fight begins (PullLight.lua, m.OnCombat), before any tick of it: the reason and the game's answers as they
-- stood a moment ago; the decision a moment later, when an own swing's event has come too.
function PL.StopAlerts()
    CancelDemo()
    lastCast, lastSwing, fightAt = -math.huge, -math.huge, nil
    hornRed, ready = nil, nil
    ticket.token = ticket.token + 1
    if ticket.frame then ticket.frame:Hide() end
end
function PL.FightBegins()
    if Db().pullLight == "off" then PL.StopAlerts(); return end
    CancelDemo()
    if not (PL.ShownNow() or PL.shownBefore) then
        ready, fightAt, hornRed = nil, nil, nil
        local why = Watching() and "light not shown" or "alerts off"
        local decided = PL.decided
        if decided then
            decided.at, decided.why = ns.Now(), why
        else
            PL.decided = { at = ns.Now(), why = why }
        end
        S.Note(m, "pull: " .. why)
        return
    end
    fightAt = ns.Now()
    local started = fightAt
    ready = nil
    hornRed = PL.plain.red == true and (PL.plain.why == "dead" or PL.plain.why == "offline")
    if (Db().pullRoast or Db().pullFlash) then Prepare() end
    ns.After(PULL_AFTER, function()
        local ok, err = pcall(Decide, started)
        if not ok and PL.Fault then PL.Fault("decide", err) end
    end)
end

-- For the options page's sample (PullLightPage.lua): the card's measures and the client's language.
sh.CARD_W, sh.CARD_H, sh.german = CARD_W, CARD_H, german
