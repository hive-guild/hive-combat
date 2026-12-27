-- Detect.lua: turns the few combat events Forever leaves readable into procs. No frames in here.
--
-- Seal procs: every Holy hit the target takes at one of the player's own melee attacks is one seal
-- activation. With Unsealed Wrath a swing can set off up to three stored seals plus the active one;
-- they arrive as several Holy hits in the very frame of the swing event (measured in game): a burst.
-- Classification waits for the fixed hit window (200 ms, or 400 ms with own lines), so a later
-- kill cannot expose a tentative wrong seal amount. Ambiguous killing batches stay silent.
-- The white hit itself arrives 0.7 to 1.5 s later, with the animation.
--
-- What a burst is made of. Seal of Command is the one damage seal that hits by chance, and what
-- the addon is about is its stored copies going off when they are released; Righteousness and the
-- like hit on every swing and are no event, and a lone proc of Command while it is the seal that is
-- up (building the copies) is left to the game's own combat text. The hits themselves cannot be told apart (same school, amounts secret), so it is worked out
-- from the seals:
--   Command up: its proc shows as a spellcast of its name in the frame of the swing. That hit is
--     Command's, any others in the burst are stored copies of the seal before.
--   Another seal up, copies of Command stored: one hit is the active seal's; the others are
--     Command's copies. Named cooldown order separates their amounts in the completed batch.
-- The stored copies are counted along (Unsealed Wrath: each swing that lands stores one of the seal
-- that is up, three at most, for 15 s; the first landed swing with another seal sets them all off),
-- since the buff itself cannot be read in combat. So a burst knows "2 of 3", and three copies that
-- all stay silent are an event of their own. Measured in game: only white swings store and release,
-- Holy Strike does neither, and a swing that is dodged releases nothing. Whether a swing landed
-- shows at once when the seal that is up always hits (its Holy hit comes with the swing), and
-- otherwise by the swing's own result, which the client reports 0.6 to 1.5 s later with the
-- animation. A dodge or parry in the very moment of the swing is not the swing's: Command's proc is
-- an attack of its own and can be avoided, and that is what such a result tells.
--
-- Windfury: the spell the player casts for the proc (Events.lua), its cooldown event in the frame
-- of the swing it came on (Windfury Weapon's 439440, and the totem's by its rank, TOTEM_CD, for whoever stands in
-- it), the client's own "extra attacks" combat text (only there while the player has it on), a
-- second main hand swing right after the first while Windfury can be on the weapon (in a group, or
-- with a temporary weapon enchant), or alone a pair of results.
-- What an extra attack did is its swing's own result, which comes with the animation like any
-- white hit's: the message stands at once and takes the amount when it arrives. Results are told
-- apart by their order alone, so only alone: in a group the target's hits are anyone's.
--
-- UNIT_COMBAT reports hits by anyone. Grouped Holy hits therefore need a positive own-line
-- match; a known inventory of copies does not identify the source of an individual hit.
--
-- The player's own lines (Events.lua, ns.linesOn): the lines of the game's combat log window can
-- be timed, not read, and with Blizzard's colours the player's own are grey. Measured in game: a
-- spell's own line comes in its frame right before its hit on the target, and a white swing that
-- landed has its own line right after the swing event, while one that missed has none. So a hit
-- arrives as own (its line before it), not own (none: someone else's), or nil (no lines, or they
-- cannot tell), and a swing is known to have landed or not at once, in a group too. A missing
-- own line remains negative evidence; repeated foreign hits never disable this check. Without
-- lines, only a known release alone without a pet, a readable absence of Retribution Aura and
-- no competing spell or extra attack can be published.
--
-- An amount from the player's own line (the window, at the bottom of the file): a line cannot be
-- read, but it can be shown, and in its field (Display.lua, SetLine) only its amount stands
-- out. Where a hit's own amount on the target never comes, its line can
-- stand in for it: copies of a release whose target died of it, and Windfury's extra attacks in a
-- group, where the target's hits are anyone's (only beside a sign of the proc: a line alone tells
-- nothing). Which line is what is told by its place in the swing's window, and every such
-- decision is written to the trace (DTH, WFL), for a recording to show which rule holds.
-- Where the client sends an extra attack a swing event of its own, its line is the one right after
-- that event, as a swing's own is (recordings with Windfury Totem: 17 of 19 procs, and the other two
-- missed).
local _, ns = ...
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.
local Plain = ns.Plain

local D = {}
ns.Detect = D
local K = {}

-- The public /hc check exception: aggregate counters, no event log.
-- Reuse these tables across fights. Existing message payloads carry scalar stamps
-- so updates move one count between buckets instead of counting a proc twice.
K.CHECK_REASONS = { "pending", "no safe line", "no strike line", "no trigger line", "cast", "ambiguous",
    "veto", "namedOnly", "multi", "icd", "inactive", "first-unreadable",
    "renderer", "target lost", "setting", "nowf", "noaddon", "later", "settings", "coloring", "filter", "events",
    "source", "colour", "collision", "format", "timestamp", "locale", "font", "widths", "error", "selftest", "unknown" }
local check
do
    local function CheckCounts()
        local counts = { one=0, two=0, avoided=0, DODGE=0, PARRY=0, MISS=0, died=0, none=0, why={} }
        for _, why in ipairs(K.CHECK_REASONS) do counts.why[why] = 0 end
        return counts
    end
    check = { active=false, id=0, swings=0, extras=0, weaponCD=0, white=0, storm=0, gap=0, lastProc=0,
        seals=0, command=0, silent=0, cdAsked=0, cdRead=0, cdActive=0, cdEdges=0, apiProcs=0,
        extraLines=0, totemLines=0, totem=CheckCounts(), weapon=CheckCounts(),
        cd={ [8516]=0, [10608]=0, [10610]=0, [10612]=0, other=0 } }
end
ns.Check = check
K.CHECK_FAMILIES = { check.totem, check.weapon }

function check.Begin(now, firstSwing)
    check.id = check.id + 1
    check.active, check.started = true, now
    check.swings, check.extras, check.weaponCD, check.white, check.storm = firstSwing and 1 or 0, 0, 0, 0, 0
    check.gap, check.lastProc, check.seals, check.command, check.silent = 0, 0, 0, 0, 0
    check.cdAsked, check.cdRead, check.cdActive, check.extraLines = 0, 0, 0, 0
    check.cdEdges, check.apiProcs = 0, 0
    check.totemLines = 0
    if check.holds then
        for key in pairs(check.holds) do check.holds[key] = 0 end
        check.ticks, check.releases, check.kills, check.generic, check.plain, check.singles = 0, 0, 0, 0, 0, 0
        check.eyes = 0
    end
    for key in pairs(check.cd) do check.cd[key] = 0 end
    for _, family in ipairs(K.CHECK_FAMILIES) do
        for key, value in pairs(family) do if type(value) == "number" then family[key] = 0 end end
        for key in pairs(family.why) do family.why[key] = 0 end
    end
end

function check.Reason(why)
    return Plain(why) and type(why) == "string" and check.totem.why[why] ~= nil and why or "unknown"
end

function check.Observe(kind, payload, numbers, shown, why)
    if not check.active or not Plain(payload) or type(payload) ~= "table" or payload.preview or payload.still then return end
    if payload._checkFight ~= check.id then return end
    if kind == "seal" then
        if not shown then return end
        if payload._checkId ~= check.id then
            check.seals = check.seals + 1
            payload._checkId, payload._checkCommand, payload._checkSilent = check.id, false, false
            -- All seal procs: a single hit's card (AllSeals.lua) is its own form, no release of Command.
            local form = payload.single and "single" or payload.kill and "kill" or payload.uncounted and "uncounted" or payload.generic and "generic"
                or payload.plain and "plain" or payload.whiff and "whiff" or "command"
            if form == "single" then check.singles = check.singles + 1
            elseif form == "kill" then check.kills = check.kills + 1
            elseif form == "generic" then check.generic = check.generic + 1
            elseif form == "plain" then check.plain = check.plain + 1 end
            local n = form ~= "single" and Plain(payload.command) and type(payload.command) == "number" and payload.command or nil
            local of = Plain(payload.stacks) and type(payload.stacks) == "number" and payload.stacks or nil
            if D.RecNote then
                D.RecNote(ns.Now(), "=card:" .. form .. (n and n > 0 and ("/" .. n .. (of and ("of" .. of) or "")) or ""))
                D.RecMark(ns.Now(), "seal")
            end
        end
        local command = payload.single ~= true and Plain(payload.command) and type(payload.command) == "number"
            and payload.command > 0
        local silent = Plain(payload.whiff) and payload.whiff == true
        if command ~= payload._checkCommand then check.command = check.command + (command and 1 or -1) end
        if silent ~= payload._checkSilent then check.silent = check.silent + (silent and 1 or -1) end
        payload._checkCommand, payload._checkSilent = command, silent
        return
    end
    local group = payload._checkFamily
    if kind ~= "windfury" or (group ~= "totem" and group ~= "weapon") then return end
    local count, bucket = check[group], "none"
    local reason = Plain(payload.reason) and payload.reason
    if shown and numbers > 0 then bucket = numbers > 1 and "two" or "one"
    elseif shown and reason then
        bucket = type(reason) == "string" and type(count[reason]) == "number" and reason or "avoided"
    end
    why = check.Reason(why or payload._checkWhy or "pending")
    if payload._checkId == check.id then
        local previous = check[payload._checkGroup]
        previous[payload._checkBucket] = previous[payload._checkBucket] - 1
        if payload._checkBucket == "none" then previous.why[payload._checkReason] = previous.why[payload._checkReason] - 1 end
    end
    count[bucket] = count[bucket] + 1
    if bucket == "none" then count.why[why] = count.why[why] + 1 end
    payload._checkId, payload._checkGroup, payload._checkBucket, payload._checkReason = check.id, group, bucket, why
end

local function CheckHold(payload, why, detail)
    if not check.active or not payload then return end
    why = check.Reason(why)
    if D.RecNote then
        local now = ns.Now()
        D.RecNote(now, "hold:" .. (detail or why))
        if D.RecMark then D.RecMark(now) end
    end
    payload._checkWhy = why
    payload._checkDetail = detail or why
    if payload._checkId == check.id and payload._checkBucket == "none" and payload._checkReason ~= why then
        local counts = check[payload._checkGroup].why
        counts[payload._checkReason], counts[why] = counts[payload._checkReason] - 1, counts[why] + 1
        payload._checkReason = why
    end
end

K.BURST_GAP = 0.05   -- Holy hits this close to the first one are the same burst (in game: the same frame)
K.LINK_BEFORE = 0.45   -- an own attack this long before the burst's first hit owns it
K.LINK_AFTER = 0.25   -- ... or this long after (the swing event can trail the damage)
K.SWING_TRAIL = 0.10   -- ... and taken for the burst's own swing (AtSwing) only this long after
K.EXTRA_GAP = 0.45   -- two main hand swings this close: the second is an extra attack
K.EXTRA_MIN = 1.0    -- ... unless the weapon is this fast anyway
K.WF_REPEAT = 0.6    -- one Windfury message per proc, whichever source saw it first
K.SEAL_MEMORY = 20     -- how long the seal before the current one is taken as the stored one
K.MAX_HITS = 6      -- amounts kept per burst
K.SAME_FRAME = 0.02   -- a Command spellcast this close to a swing is its proc, not the seal being cast
K.PROC_LAG = 0.20   -- a hit lands in the frame of what set it off, or this much later at most
K.HIT_LAG = 0.20   -- ... and the hits of a release this much later. Measured: the server sends
                            -- them at most 0.124 s after the swing (combat log), and in all
                            -- recordings every Holy hit later than 0.15 s without a cast was Retribution
                            -- Aura's or a tick (no line of the player's). It was 0.40 s, which took the
                            -- aura for a copy (0/3 shown as 1/3 without the lines).
K.HIT_LAG_SURE = 0.40   -- ... and for hits the player's own lines tell as theirs: the aura is never
                            -- one of those, so a slow connection keeps the room it had
K.LOOSE_KEPT = 6      -- loose Holy hits remembered for a tick's beat
K.TICK_SLACK = 0.06   -- a Holy hit of no swing or cast a second (or two) after the last one, give or take this: a tick
K.CONS_TICK = 0.15   -- a tick's own CD to its hit: 0 to 106 ms in four HIVE recordings (200 tick groups)
K.CONS_ON_TARGET = 2.2  -- a tick seen on the target counts for this long (two tick periods and delivery)
K.SEAL_LAG = 0.15   -- the seals' hits after their swing: up to 0.115 s in the recordings
K.CONS_LAG = 0.03   -- historical narrow CD association; never identifies a hit while a known ground cast is active
K.STACK_MAX = 3      -- stored copies of a seal
K.STACK_TIME = 15     -- ... and how long they keep
K.SEAL_TIME = 30     -- a seal runs this long from its cast (18 of 18 that ran out in a server log)
K.SEAL_SLACK = 0.1    -- ... give or take this in the client: the cast's and the swing's events each have their own delay
K.STACK_KEPT = 6      -- swings remembered per seal: more than can be stored, so one that turns out dodged can go
K.WHIFF_STACKS = 2      -- copies of Command that have to stay silent together to be worth a message ("0/2" too)
K.WHIFF_WAIT = K.HIT_LAG_SURE -- no zero-hit claim before the same bounded hit window closes
K.RESULT_MIN = 0.30   -- a swing's own result (hit, dodge, ...) comes with its animation: this long after it
K.RESULT_WAIT = 1.70   -- ... and this long at most
K.PAIR_GAP = 0.15   -- a physical result this soon after the last, with no swing waiting for it: an extra attack's
K.CAST_GUARD = 0.25   -- ... unless the player cast something this shortly before (its own blow lands beside the swing)
K.WF_TAIL = 0.12   -- the lines of Windfury's extra attacks: in the swing's frame or this soon after (MSBT's records)
K.WEAPON_MISS_TAIL = 0.42 -- WCL A2: first avoided weapon result up to 408 ms
K.WEAPON_TAIL = 0.23   -- FFT's measured client line delay; a separate weapon proc context
K.TYPED_TAIL = 0.23   -- typed Totem lines: includes 70/100/130 ms client frames, still bounded
K.WIN_LINES = 16     -- lines and Shadow hits kept in their original order;
                             -- a busy frame in the recordings had eleven
K.WIN_SEQ = 24     -- events of a window kept in short for the trace
K.FRAME_LATER = 0.001  -- a timer this short runs once every event of its own frame is in (the next frame)
K.CD_END = 1.5    -- Windfury's proc as a cooldown: its event comes again this long after, as it ends
K.CD_SLACK = 0.1    -- ... give or take this

-- Results of a physical attack that did not land.
K.AVOIDED = { MISS = true, DODGE = true, PARRY = true, IMMUNE = true, EVADE = true, DEFLECT = true }
-- Non-direct-physical casts (mana consumables, buffs, shouts, DoTs, utility, totems, shields, imbues):
-- these never produce an immediate direct physical SPELL_DAMAGE line, so they must not set
-- state.castLineAt (non-shaman Windfury Totem) or batch.prev = "cast" (shaman Windfury Weapon).
K.NON_PHYS_CASTS = {}
for _, id in ipairs({
    -- Mana-only consumables (Events.lua C.MANA_ONLY_CASTS)
    437, 438, 2023, 11903, 17530, 17531, 21395, 21396, 1309726,
    -- Warrior shouts, buffs, stances, bleeds, utility
    6673, 5242, 6192, 11549, 11550, 11551, 25289, -- Battle Shout
    7386, 7405, 8380, 11596, 11597, -- Sunder Armor
    772, 6546, 6547, 6548, 11572, 11573, 11574, -- Rend
    2687, 18499, 1329555, 676, 355, 1161, 2565, 871, 12975, 12976, -- Bloodrage, Berserker Rage, Reckless Swings,
    -- Disarm, Taunt, Challenging Shout, Shield Block, Shield Wall, Last Stand
    1160, 6190, 11554, 11555, 11556, -- Demoralizing Shout
    12292, 1719, 20230, 12328, 71, 2457, 2458, -- Death Wish, Recklessness, Retaliation, Sweeping Strikes, Stances
    100, 6178, 11578, 5246, 12323, -- Charge, Intimidating Shout, Piercing Howl
    -- Rogue buffs, debuffs, DoTs, utility
    5171, 6774, -- Slice and Dice
    8647, 8649, 8650, 11197, 11198, -- Expose Armor
    1334481, 1334482, 1334483, 1334484, 1334485, -- Sundered Armor, what both trigger from 1.60.2 on
    1833, 408, 8643, -- Cheap Shot, Kidney Shot
    703, 8631, 8632, 8633, 11289, 11290, -- Garrote
    1943, 8639, 8640, 11273, 11274, 11275, -- Rupture
    1784, 1785, 1786, 1787, 5277, 13750, 13877, 2983, 8696, 11305, 1856, 1857, 14177, 14185, 14183, 2094,
    1966, 6768, 8637, 11303, 25302, -- Feint
    1316709, 1325756, 1325757, 1325758, 1329326, 1310703, 9512, 1725, 6770, 2070, 11297, -- Death Mark, Ghostly Strike/Venom buffs, Thistle Tea, Distract, Sap
    -- Druid DoTs, buffs, utility, forms
    1079, 9492, 9493, 9752, 9894, 9896, -- Rip
    5217, 6793, 9845, 9846, -- Tiger's Fury
    770, 778, 9749, 9907, 16857, 17390, 17391, 17392, -- Faerie Fire (regular & feral)
    5211, 6798, 8983, 6795, 5209, 22812, 428713, 22842, 428708, 1322605, -- Bash, Growl, Challenging Roar, Barkskin, Frenzied Regen, Shifting Power
    5487, 9634, 768, 783, 24858, 5229, 1850, 9821, 5215, 6783, 9913, 16979, 29166, -- Forms, Enrage, Dash, Prowl, Feral Charge, Innervate
    99, 1735, 9490, 9747, 9898, -- Demoralizing Roar
    16864, 408255, 9005, 9823, 9827, 8998, 9000, 9892, -- Omen of Clarity, Eclipse, Pounce, Cower
    -- Hunter buffs, aspects, utility
    1130, 14323, 14324, 14325, 3045, 1227772, 20554, 1286304, 19574, 5384,
    13165, 14318, 14319, 14320, 14321, 14322, 25296, 13163, 5118, 13159, 13161, 20043, 20190, 415423, 415718,
    1310726, 415407, 19263, 1543, 19577, -- Expose Prey, Rapid Killing, Deterrence, Flare, Intimidation
    -- Cross-class racials, combat potions (EndgameProcs.lua), and on-use melee trinkets
    20572, 26297, 20594, 7744, 20549, -- Blood Fury, Berserking, Stoneform, WotF, War Stomp
    17528, 6615, 24364, 3169, 11359, 2379, 4941, 17540, -- Mighty Rage, FAP, LAP, LIP, Restorative, Swiftness, Stoneshield
    1251919, 1251922, 1251923, 1251924, 1251931, 1251932, -- Forever Spellblasting Potions
    1251933, 1251935, 1251936, 1251937, 1251938, 1251940, -- Forever Frenzy Potions
    1251942, 1251944, 1251945, 1251946, 1251947, 1251948, 1251986, -- Forever Mender's & Venomous Blood Potions
    24427, 25891, 28866, 28777, 26480, 29602, -- Diamond Flask, Earthstrike, Kiss of the Spider, Slayer's Crest, Swarmguard, Jom Gabbar
    -- Shaman totems, shields, buffs, imbues
    8512, 10613, 10614, 8075, 8160, 8161, 10442, 25361, 8835, 10627, 25359, 8143,
    8071, 8154, 8155, 10406, 10407, 10408, 2484, 5730, 6390, 6391, 6392, 10427, 10428,
    3599, 6363, 6364, 6365, 10437, 10438, 8190, 10585, 10586, 10587, 8227, 8249, 10526, 16387,
    8181, 10478, 10479, 8184, 10537, 10538, 10595, 10600, 10601, 5675, 10495, 10496, 10497,
    5394, 6375, 6377, 10462, 10463, 16190, 17354, 17359, 1325256,
    8166, 8170, 8177, 25908, 6495, 15107, 15111, 15112, 36936,
    324, 325, 905, 945, 8134, 10431, 10432, 408510, 974, 16166, 16188, 2645,
    8232, 8235, 10486, 16362, 8017, 8018, 8019, 10399, 16314, 16315, 16316,
    8024, 8027, 8030, 16339, 16341, 16342, 8033, 8038, 10456, 16355, 16356,
}) do K.NON_PHYS_CASTS[id] = true end
-- Windfury Weapon on Forever is no extra attack: its proc strikes the target up to twice with a
-- special attack of its own (spell 439440), 29 to 47 ms after the hit
-- that procced it, and starts a cooldown of 1.5 s (wowsims/forever #937 and #644; server logs).
-- No swing event comes for those strikes. Client lines can lag the swing by up to
-- 0.230 s (Forever Floating Text, Core.lua); the server's near-synchronous timestamps do not
-- establish their client timing. WeaponFinish waits for the bounded proc lines. Target
-- results come another 0.2 to 0.6 s later. An older guess had the hits in the swing's frame
-- (WeaponStrike), kept for alone. Windfury Totem's extra attack is a white swing with an event of its own.
-- The weapon's own cooldown events: the totem's (8516, 10608, 10610, 10612) are no sign of the weapon,
-- nor the imbue's ranks (8232, 8235, 10486, 16362: ForeverAuras' SecretAuraRanks), which are its cast.
K.WEAPON_CD = { [439440] = true, [16361] = true }
-- Windfury Totem's proc as the client names it, by the rank of the totem the shaman put down:
-- 8516 (rank 1, totem 8512), 10608 (rank 2, totem 10613), 10610 (rank 3, totem 10614), as the
-- server logs have them. With 10608 alone, a group whose shaman has rank 3 sees no proc confirmed
-- and none shown.
-- Ranks to come are told by their name in Events.lua (TotemProc, the totem argument below);
-- these IDs stand for a replay and for a client whose names cannot be read.
K.TOTEM_CD = { [8516] = true, [10608] = true, [10610] = true }
-- One Echo per landed white swing, independently of the active seal's rank (Twist.lua).
K.ECHO_IDS = { [1311701] = true, [1311703] = true, [1311704] = true, [1311705] = true, [1328198] = true, [1328206] = true }
K.STRIKES_MAX = 2       -- the weapon's strikes at one proc
K.FLIGHT_MAX = 1.5     -- a cast before a swing whose hit may still land in its strikes
-- When the target's result of an extra attack comes: about 2.1 s after its swing event, behind the
-- animation (server log against the client: both dodged extra attacks at 2.079 and
-- 2.085 s, 25 of 43 landed ones' at 1.96 to 2.25 s; a main swing's after 0.61 to 0.68 s). The
-- client sends it only while that enemy is the target, and of anyone's results on it.
K.AVOID_FROM, K.AVOID_TO = 1.9, 2.3
K.EXTRA_WAIT = K.AVOID_TO + 0.1   -- an extra attack's own result is waited for this long (Expire)

local function EmitWindfury(payload)
    -- Proc confirmation is independent of amount assignment. Display already
    -- withholds a bare card and queues a confirmed payload's sound only once.
    if not ns.DEV and payload._checkFamily ~= "weapon"
        and payload.confirmed ~= true and not payload.lines and not payload.reason then return end
    ns.Emit("windfury", payload)
end

local state
local Consecration = {margin=.30}
-- Four HIVE recordings: 299 own damage rows + one miss, 200 tick groups,
-- all with a tick CD. Client UC phase from cast+n is -75..+127ms; CD can
-- precede UC by 106ms. .30 exceeds twice both observed bounds. It is not
-- hit identity or a promise that every future callback will be delivered.
function Consecration.Active(now)
    return state.consUntil and now <= state.consUntil
end
function Consecration.Risk(now)
    if not Consecration.Active(now) then return false end
    local cast=state.consPreciseAt
    -- Only the five known 8s/1s ranks, with an uninterrupted seen cast,
    -- permit a gap. Recasts, log revisions and startup history stay broad.
    if not cast then return true end
    local elapsed=now-cast
    if elapsed<=Consecration.margin then return true end
    local tick=math.floor(elapsed+.5)
    return tick>=1 and tick<=8 and math.abs(elapsed-tick)<=Consecration.margin+.000001
end
function Consecration.Near(now)
    return state.consAt and math.abs(now-state.consAt)<=Consecration.margin
end
function Consecration.Beat(now)
    local at=state.consBeatAt
    -- Two own Holy hits away from swings establish a possible ground cadence.
    -- A matching later amount cannot identify a seal, even with no tick CD.
    -- Keep the normal delivery tail; a missed entire period ends this evidence.
    local risk=at and now-at>=1-K.TICK_SLACK and now-at<=1+K.HIT_LAG_SURE
    if at and now-at>1+K.HIT_LAG_SURE then state.consBeatAt=nil end
    if risk then state.consBeatAt=now end
    local swing,cast=state.swingAt,state.holySpellAt
    if (not swing or now-swing>K.HIT_LAG_SURE) and (not cast or now-cast>K.HIT_LAG_SURE) then
        local loose=state.consLoose
        for i=1,#loose do
            if loose[i]>0 and math.abs(now-loose[i]-1)<=K.TICK_SLACK then state.consBeatAt=now end
        end
        if loose[1]~=now then
            for i=K.LOOSE_KEPT,2,-1 do loose[i]=loose[i-1] end
            loose[1]=now
        end
    end
    return risk
end
function Consecration.BeforeSwing(now)
    local b = state.burst
    if b and not b.owned and not b.published and not b.dropped and not b.atCast
        and now >= b.start and now-b.start <= K.SWING_TRAIL then
        b.beforeSwing = true
        if (Consecration.Risk(b.start) or Consecration.Risk(b.lastAt) or Consecration.Near(now))
            and not b.consIdentified then b.consRisk = true end
        -- A wholly pre-SW seal batch is no loose-tick observation for later
        -- swings. An already established cadence still vetoes this burst.
        for i=1,#state.consLoose do
            if state.consLoose[i]>=b.start and state.consLoose[i]<=b.lastAt then state.consLoose[i]=0 end
        end
    end
    -- Keep the CD across SW: its delivered tick can follow the swing or arrive
    -- on another target. Never consume a post-swing seal by a timing guess.
end
-- The ground was seen hitting the current target lately: a tick's CD followed by an own Holy hit away
-- from any swing of the player's.
function D.ConsOnTarget(now)
    return state.consTargetAt ~= nil and state.consTarget == state.target and now - state.consTargetAt <= K.CONS_ON_TARGET
end
-- Shared completion shape for casts that arrive after a seal group.
-- Timing, target continuity and competing sources are checked by the caller.
function Consecration.ClosedHitsMatch(burst, record)
    if not (burst and record and record.sealClosedHits) then return false end
    if record.sealClosedHits == burst.total then return true end
    return burst.totemAfterClose == record.sealClosedHits
        and burst.total == record.sealClosedHits + 1
end

function Consecration.ClosedSealShape(burst, record)
    local order = record and record.holyOrder
    if not burst or not order then return false end
    local complete = Consecration.ClosedHitsMatch(burst, record)
    local onlyR = #order == 1 and order[1] == "R" and burst.total == 1
        and burst.payload and burst.payload.command == 0
    local plainR = burst.release and burst.release.seal.always and burst.release.by.chance
        and not burst.release.uncertain and not burst.proc
        and #order == 1 and order[1] == "R" and burst.total == burst.release.n
        and burst.payloadValid and burst.payload and burst.payload.plain and (burst.payload.own or 0) == 0
    local onlyC = #order == 1 and order[1] == "C" and burst.total == 1 and burst.proc
        and burst.payloadValid and burst.payload and burst.payload.lone
        and burst.payload.command == 1 and not burst.release
    return complete or onlyR or plainR or onlyC, complete or onlyR or plainR or onlyC
end
function D.OnConsecrationCast(now, knownRank)
    -- A second ground may leave the previous last tick behind it. Public
    -- spell data specify the nominal period, not overlapping-ground order.
    local unknownTick = state.consAt and now-state.consAt<=8+K.HIT_LAG_SURE
        and not (state.consUntil and state.consAt<=state.consUntil)
    local uninterrupted = not (Consecration.Active(now) or unknownTick) and now-state.historyAt>8+K.HIT_LAG_SURE
    -- A recast can split a group already collecting the old ground's last
    -- tick and the swing's seal hits. Apply the same proof at publication
    -- whether the group opened before or after the cast, including closed
    -- groups still waiting for their original deadline.
    if knownRank then
        local function mark(b)
            if b and not b.published and not b.dropped and now >= b.start and now-b.start <= K.HIT_LAG_SURE then
                b.freshGround = true
                -- Preserve the same completed groups as a later direct cast.
                -- Once the swing's delivery window ended, early C/R names may
                -- also describe the settled group (seen in a recorded pull).
                local record = b.record
                local order = record and record.holyOrder
                local closedShape = Consecration.ClosedSealShape(b, record)
                local deliveryOver = record and now - record.at > K.HIT_LAG_SURE
                local closed = uninterrupted and b.owned and b.target == state.target
                    and state.swingRecord == record and order and #order > 0
                    and not b.extraFrom and b.payloadValid and b.payload
                    and now > b.lastAt + K.BURST_GAP and (closedShape or deliveryOver)
                b.beforeFirstGround = closed and { hits=b.total, names=#order, lastAt=b.lastAt,
                    command=b.payload.command, source=b.payload.sourceSeal, active=b.payload.activeSeal } or nil
            end
        end
        mark(state.burst)
        for _, b in ipairs(state.sealPending) do mark(b) end
    end
    state.consPreciseAt = knownRank and uninterrupted and now or nil
    state.consCastAt = now
    state.target.groundRank = knownRank
    state.consUntil = now + 8 + K.HIT_LAG_SURE
end
local WeaponSwing   -- the weapon line collector, below
local TypedMiss
local ShamanStormTotem -- below, with the cooldown events
local LostBatch -- below, with the weapon killing-blow handler
local function AloneWithoutPet()
    if ns.InGroup() or not _G.UnitExists then return false end
    local ok, pet = pcall(_G.UnitExists, "pet")
    return ok and Plain(pet) and pet == false
end

function D.Reset(reason)
    local previous = (reason == "log" or reason == "resume") and state
    state = {
        historyAt = ns.Now(), -- reset/log change loses the phase, never the remaining lifetime
        target = {},       -- event identity: target changes can share a timestamp with the next swing
        hands = {},
        trigger = nil, triggerBefore = nil,
        mainAt = nil, mainDuration = nil,
        burst = nil,
        sealPending = {}, -- unpublished groups, including those closed by target/swing changes
        claimedCopies = {}, -- source inventories already bound, independent of publication timers
        claimedSnap = nil, -- copy-on-write snapshot shared across bursts until claimedCopies mutates
        windfuryAt = nil,
        seal = nil, sealBefore = nil, sealAt = nil,
        sealCastAt = nil,   -- the last cast of a seal, the same one again too (SealSwungBefore)
        sealSwing = nil,    -- the last swing a Holy hit came with (SealSwungBefore)
        sealSwingBefore = nil, -- ... and the one before it
        swingAt = nil,      -- the last swing of either hand
        commandCast = nil,  -- the last spellcast of Command's name: the seal being cast, or its proc
        commandAt = nil,    -- the last proc of Command while it was the seal that is up
        commandUsed = nil,  -- ... and the proc that a burst has already been given
        stack = { seal = nil, times = {}, at = 0 },  -- the stored copies, as counted along: the swings that stored them
        release = nil,      -- the copies the last swing with another seal set off: { seal, n, at, used, ... }
        pending = {},       -- swings whose own result has not arrived yet, oldest first
        extra = {},         -- of those, the extra attacks: by their time, the Windfury message they belong to
        landed = {},        -- ... and by their time, whether they landed, where the player's own lines told
        wf = nil,           -- the last Windfury message: { at, payload, source }
        wfHeldAt = nil,     -- the swing whose extra attacks' lines wait for a sign that Windfury procced
        wfHeldLines = nil,  -- ... and those lines
        cdSwing = nil,      -- the swing the client last named a seal after (D.OnSealCooldown)
        cdFirst = nil,      -- ... and the seal it named first: "C" or "R"
        wfCdSwing = nil,    -- the main hand swing Windfury's cooldown event was last taken for
        cdAt = nil,         -- ... and when
        cdWait = nil,       -- such an event in a frame whose swing event has not come yet
        cdSeen = false,     -- Windfury Weapon's event has told a proc at a swing since the addon loaded (ExtraResult)
        weaponCdAt = nil,   -- Windfury Weapon's last cooldown event that began a cooldown (WeaponStrike)
        strikes = nil,      -- the weapon's strikes at the last swing, until its frame is judged (StrikesEnd)
        extraAt = nil,      -- the swing an extra attack is known for whose burst has not begun yet (ExtraAttack)
        extraN = 0,         -- ... and how many: the most that one kind of sign told
        extraText = nil, extraSwings = nil, extraProcs = nil,   -- ... and how many each kind told (Told)
        commandSwing = nil, -- the swing the last proc of Command (its spell) came with
        attackAt = nil,     -- the swing the copies were last counted for (Attack)
        attackStackAt = nil,-- ... and when the copies before it were stored
        countedFrom = nil,  -- the first swing whose copies were counted, with a seal known (Uncounted)
        recast = nil,       -- the last seal cast was of the seal already up (Uncounted)
        sealSure = nil,     -- the seal that is up is known by its cast or aura, not only by a proc
        beforeSure = nil,   -- ... and so was the seal before it
        resultAt = nil,     -- the last physical result that was a swing's own
        resultSwing = nil,  -- ... and that swing
        lostBurst = nil,    -- the burst a change of target ended: a release the target died of
        castAt = nil,       -- the last cast that is no seal: a physical result in its frame is that cast's
        pendingHolyCasts = {}, -- bounded unresolved casts, including those before the next swing
        procAvoided = nil,  -- the last proc of Command that the target avoided (in the frame of a swing)
        loose = { 0, 0, 0, 0, 0, 0 },   -- the last Holy hits in the frame of no swing and no cast (a tick's beat)
        consAt = nil,       -- Consecration's cooldown event (1280347) not yet matched to its tick
        consSeen = false,   -- the client names Consecration's ticks: the beat is not needed
        consUntil = nil,    -- lifetime from a readable own cast; independent of target
        consLoose = {0,0,0,0,0,0}, -- own Holy candidates outside a swing/cast window
        consBeatAt = nil,   -- observed cadence; no amount identity or fixed ground duration
        totemWaiters = {},  -- active non-shaman Windfury Totem resolution waiters (survive target changes/next procs)
        prevTarget = nil,   -- previous target generation for late named totem lines or callbacks
        prevTargetAt = nil,
        prevTargetAnchor = nil,
        prevTriggerAt = nil,
        commandProcAt = nil, -- frame of a Seal of Command proc cast (20424)
        totemCastAt = nil,  -- last Windfury-capable spellcast (separates duplicate callbacks from new triggers)
        totemCastAnchor = nil,
        mainTriggerAt = nil, -- last non-extra main-hand swing timestamp
        pendingLoose = nil, -- pending same-frame LooseTotem waiting for ns.After(0)
        lastLooseAt = nil,  -- timestamp of the last LooseTotem proc on this target
        lastTotemProcAt = nil, -- timestamp of the last confirmed non-shaman Windfury Totem proc
        lastTotemProcTarget = nil,
        totemTriggers = {}, -- recent Windfury-capable triggers on this fight (caps older waiters on newer triggers)
    }
    if previous then
        -- The class listener keeps the seal, its swings and confirmed copies
        -- current even during a proc pause. No damage window crosses that gap.
        for _,key in ipairs({"seal","sealBefore","sealAt","sealCastAt","sealSure","beforeSure","recast",
            "copyUnknown","copyUnknownSeal","countedFrom","provenSeal","provenCopies","provenAt",
            "echoWrath","sealEpoch","claimedCopies"}) do state[key]=previous[key] end
        if reason == "log" then
            -- A log revision alone leaves spell, swing and cooldown observations intact.
            for _,key in ipairs({"consAt","consUntil","consCastAt","consSeen","consLoose","consBeatAt",
                "weaponLastProc","weaponLastSign","cdSeen","wfCdSwing","cdAt",
                "commandCast","commandAt","commandUsed","mainAt","mainDuration",
                "castAt","holySpellAt","holyCastAt","procCastAt","pendingHolyCasts","castOverflowAt","projectileOverflow","reactiveHolyUntil",
                "sealSwing","sealSwingBefore","recastSwing","lastWeaponCast","totemSignAt"}) do state[key]=previous[key] end
        end
        -- A log revision supplies a new target token without a target
        -- change. Casts pending on the old current target may still land.
        for _, cast in ipairs(state.pendingHolyCasts) do
            if cast.target == previous.target then cast.targetUncertain = true end
            cast.missCoverageLost = true
        end
        -- Stored copies and their existing proof remain facts; the pending
        -- release and every amount assignment are discarded.
        state.stack=previous.stack
        local r=previous.swingRecord
        if r and not r.copyLanded and not r.echo and ns.Now()-r.at<=K.HIT_LAG_SURE then
            -- A dropped in-flight result may still have been a miss. Keep
            -- the inventory simulation, but no exact copy count from it.
            -- A lost building result changes the count, not the family.
            -- A provisional discharge or an earlier ambiguous kill can also
            -- change the family; never claim that narrower recovery proof.
            if not previous.copyUnknown then
                local discharge = previous.release and previous.release.record == r
                state.copyUnknownSeal = not discharge and previous.stack.seal or nil
            end
            state.copyUnknown=true
            state.provenSeal,state.provenCopies,state.provenAt=nil,0,nil
        end
    end
    if D.WinReset then D.WinReset() end
    if ns.Ledger then ns.Ledger.Reset() end
    if ns.WindfuryLedger then ns.WindfuryLedger.Reset() end
end
D.Reset()

-- Holy Shield's four charges may expire early, never later than its ten-second
-- lifetime. Keep the cast proof even across target/filter changes and a shield
-- swap: queued damage may still arrive after the equipment changed.
function D.OnReactiveHolyCast(now)
    state.reactiveHolyUntil = now + 10 + K.HIT_LAG_SURE
end

-- A main-hand swap or loss of Unsealed Wrath removes stored Echoes. A queued
-- count from the previous weapon must not turn the new weapon's first hit into a release.
function D.DropSealCopies()
    state.swingRecord = nil
    state.sealEpoch = (state.sealEpoch or 0) + 1
    state.copyNotice = nil
    if ns.Ledger then ns.Ledger.Reset() end
    state.copyUnknown, state.copyUnknownSeal, state.provenSeal, state.provenCopies, state.provenAt = nil, nil, nil, 0, nil
    state.recastSwing = nil
    if state.release then state.release.used = true end
    state.stack, state.release, state.countedFrom = { seal = nil, times = {}, at = 0 }, nil, nil
    -- Invalidating capability/counts cannot create a fresh copy inventory.
    -- Keep prior consumption until a real new release supplies its own proof.
end

function D.OnWrathKnown(known, changed)
    if changed or known == false then state.echoWrath, state.swingRecord = nil, nil end
    if known == nil and state.echoWrath then return end
    ns.unsealedWrath = known
    if known == true then return end
    D.DropSealCopies()
end

-- The player's own lines around the last main hand swing (the window, at the bottom of the file).
-- Fixed arrays, reused by every window: in a raid lines come by the hundred, and none may leave
-- garbage. The kind of each entry:
--   swing   the line right after a swing: the swing's own (its hit comes with the animation)
--   hit     a hit on the target followed it: a spell's
--   heal    a heal of the player's followed it, or it was a Shadow hit's heal (Touch of the Grave)
--   cast    it came right after a cast of the player's: the cast's own
--   after   it came after the target died or changed: nothing of the swing's any more
--   shadow  no line: a Shadow hit on the target, whose heal is one of the free lines after it
--   extra   the line right after an extra attack's own swing event: that attack's
--   free    none of these: a hit whose own hit on the target never came, or an extra attack
local win = {
    at = nil,                         -- the main hand swing the window opened with
    n = 0, text = {}, time = {}, kind = {}, event = {},
    last = nil, lastAt = nil,         -- the line that was the last event, while its frame lasts
    prev = nil, prevAt = nil,         -- what a line coming now comes right after: "swing", "extra", "cast", "heal"
    extras = 0,                       -- the extra attacks' own swing events in it
    after = false, afterAt = nil,     -- true once the target died or changed; "next": the next line is the killing blow's
    died = false,                     -- ... in the swing's own frame
    seq = {}, seqN = 0,               -- the window's events in short, for the trace
    healBefore = {},                 -- a following heal line can clear a tentative extra-line veto
    phys = {}, ownCast = {},          -- a spell line whose own result was a physical hit; what the line is (SpellLine)
    late = {},                        -- a line after the target died or changed (its kind may read "typed")
}

local function ConfirmExtraLine(token)
    local wf = token and token.wf
    if not (token and token.extraAnnounced and not token.extraConfirmed and wf
        and wf.family == "totem" and wf.payload.confirmed) then return end
    token.extraConfirmed, wf.payload.extraLine = true, true
    if check.active then check.totemLines = check.totemLines + 1 end
end

function D.WinReset()
    win.token = nil
    win.epoch = (win.epoch or 0) + 1
    state.totemChain, state.chainDisplay = nil, nil
    state.weaponBatch, state.weaponProbe = nil, nil
    state.totemTrigger = nil
    state.physPending, state.physLines = nil, nil
    win.at, win.n, win.seqN, win.after, win.died, win.last, win.prev = nil, 0, 0, false, false, nil, nil
    win.extras, win.overflow = 0, false
    win.healPending = nil
    win.echoFirst, win.echoSecond, win.echoBad, win.extraAt, win.extraLine, win.wfConfirmed = nil, nil, nil, nil, nil, nil
    win.extraHeard, win.killed, win.killIndex, win.weaponCd, win.targetDead = nil, nil, nil, nil, nil
    win.typed, win.typedSwing, win.typedSwingAt, win.typedExtraBad = nil, nil, nil, nil
end

-- A decision about lines, for the trace: the rule, what was decided, how many lines, and the
-- window's events in short: SW a main hand swing, SX one right after it, OH the off hand, L an own
-- line, LK the player's killing blow, LO another line, UC a hit on the target, US a Shadow hit, UA
-- a result that did not land, UH a heal on the player, SC a cast, SP a proc's spell, CT the game's
-- "extra attacks" text, TG a change of target.
-- The Windfury record for /hc check: testers cannot use the
-- developer tools, only copy text. Per main-hand swing of the current fight: what came
-- after it, in milliseconds. Only kinds, IDs and the addon's decisions; never an amount,
-- a name or a protected value. Kept in memory, the newest swings only.
local wfRec = { swings = {}, fight = 0 }
K.REC_SWINGS, K.REC_ITEMS, K.REC_GAP = 40, 24, 1.0
-- Over the limit, the oldest entry without Windfury goes first: the record's purpose is the
-- last swings with Windfury (a check in the game kept only 2 of 6 procs).
function wfRec.Prune(list)
    if #list <= K.REC_SWINGS then return end
    for i = 1, #list - 1 do
        if not (list[i].wf or list[i].seal) then table.remove(list, i); return end
    end
    table.remove(list, 1)
end
K.SPELL_MISS_REASON = {
    SPELL_MISSED = "avoided", SPELL_MISSED_DODGE = "DODGE", SPELL_MISSED_PARRY = "PARRY",
    SPELL_MISSED_MISS = "MISS", SPELL_MISSED_BLOCK = "BLOCK", SPELL_MISSED_IMMUNE = "IMMUNE",
    SPELL_MISSED_EVADE = "EVADE", SPELL_MISSED_DEFLECT = "DEFLECT", SPELL_MISSED_ABSORB = "ABSORB",
    SPELL_MISSED_RESIST = "RESIST", SPELL_MISSED_REFLECT = "REFLECT",
}
K.U_HIT_TOKENS = {
    [true] = { p = "Up", h = "Uh", m = "Um", ["?"] = "U?" },
    [false] = { p = "U-p", h = "U-h", m = "U-m", ["?"] = "U-?" },
}
local function RecCanNote(now)
    if not check.active then return false end
    local list = wfRec.swings
    local swing = list[#list]
    if wfRec.fight ~= check.id or not swing then return false end
    if now - swing.at > K.REC_GAP then return true end
    if swing.n >= K.REC_ITEMS then swing.more = true; return false end
    return true
end
-- Store raw token + integer ms offset + optional suffix during combat (zero string.format / concat);
-- formatted lazily in D.RecLines only when /hc check is invoked.
local function RecNote(now, item, ext)
    if not check.active then return end
    local list = wfRec.swings
    local swing = list[#list]
    if wfRec.fight ~= check.id or not swing then return end
    if now - swing.at > K.REC_GAP then
        -- Nothing of its swing any more (Stormstrike, a spell): a segment of its own.
        list[#list+1] = { at = now, items = { "--" }, dt = { 0 }, n = 1, wf = false }
        wfRec.Prune(list)
        swing = list[#list]
    end
    local n = swing.n
    if n >= K.REC_ITEMS then swing.more = true; return end
    n = n + 1
    swing.n = n
    swing.items[n] = item
    swing.dt[n] = math.floor((now - swing.at) * 1000 + .5)
    if ext ~= nil then
        local ex = swing.ext
        if not ex then ex = {}; swing.ext = ex end
        ex[n] = ext
    end
end
D.RecNote = RecNote
function wfRec.Swing(now)
    if not check.active then return end
    if wfRec.fight ~= check.id then wfRec.fight, wfRec.swings = check.id, {} end
    local list = wfRec.swings
    list[#list+1] = { at = now, items = {}, dt = {}, n = 0 }
    wfRec.Prune(list)
end
-- The record's lines: the last swings with a Windfury callback, decision or extra swing
-- (key "wf", "WF"), or a paladin's with a seal release, hold or tick ("seal", "SL").
function D.RecLines(max, key, prefix)
    key, prefix = key or "wf", prefix or "WF"
    local out, list = {}, (wfRec.fight == check.id) and wfRec.swings or {}
    for i = #list, 1, -1 do
        local swing = list[i]
        if swing[key] then
            local parts, line = {}, prefix
            local function push(tok)
                local add = " " .. tok
                if #line > #prefix and #line + #add > 80 then
                    parts[#parts + 1] = line
                    line = (prefix .. add):sub(1, 80)
                else
                    line = (line .. add):sub(1, 80)
                end
            end
            local items, dt, ext = swing.items, swing.dt, swing.ext
            for j = 1, swing.n do
                local tok = items[j]
                if ext and ext[j] ~= nil then tok = tok .. tostring(ext[j]) end
                local ms = dt[j]
                if ms ~= 0 then tok = tok .. string.format("%+d", ms) end
                push(tok)
            end
            if swing.more then push("...") end
            parts[#parts + 1] = line
            if #out > 0 and #out + #parts > max then break end
            local take = math.min(#parts, max - #out)
            for p = take, 1, -1 do table.insert(out, 1, parts[p]) end
            if #out >= max then break end
        end
    end
    return out
end
function D.RecMark(_, key)
    local list = wfRec.swings
    local swing = wfRec.fight == check.id and list[#list]
    if swing then swing[key or "wf"] = true end
end

-- A paladin's seal steps, for /hc check (the check is to help with
-- paladin problems too): the record gets the step and its reason or count, never an amount;
-- the fight's counters the holds by reason, the ticks left out and the releases.
K.SEAL_HOLDS = { "consecration tick", "ambiguous direct hits", "copy bound", "unowned results",
    "incomplete observation", "unknown stack", "kill split", "holy cast", "split unknown", "lone hit",
    "fresh ground name", "fresh ground unnamed", "ground copy name",
    "late judgement", "late recast", "only tick", "below minimum", "unknown seal", "reactive holy", "seal conflict",
    "already claimed", "uncounted copies", "extra proc", "wrath unknown", "own hit only", "whiff off", "single" }
check.holds, check.ticks, check.releases, check.kills, check.generic, check.plain, check.singles = {}, 0, 0, 0, 0, 0, 0
check.eyes = 0
for _, why in ipairs(K.SEAL_HOLDS) do check.holds[why] = 0 end
local function SealTrace(tag, a, ...)
    if check.active and ns.sealClass then
        local now = ns.Now()
        local note = (type(a) == "string" or type(a) == "number") and Plain(a) and (":" .. tostring(a)) or ""
        -- A hold's cause where it gives one as text (reactive holy: what made it a risk).
        local cause = ...
        if tag == "SEALHOLD" and type(cause) == "string" then note = note .. "/" .. cause end
        RecNote(now, tag .. note:gsub(" ", "-"))
        D.RecMark(now, "seal")
        if tag == "SEALHOLD" and check.holds[a] then check.holds[a] = check.holds[a] + 1
        elseif tag == "TICK" then check.ticks = check.ticks + 1
        elseif tag == "EYE" then check.eyes = check.eyes + 1
        elseif tag == "REL" then check.releases = check.releases + 1 end
    end
    ns.Trace(tag, a, ...)
end

local function Decide(tag, rule, decision, n)
    if check.active and (tag == "WFL" or tag == "WFR") then
        RecNote(ns.Now(), "=" .. tostring(rule) .. ":" .. tostring(decision) .. (n and n ~= 0 and ("/" .. n) or ""))
    end
    if not (ns.db and ns.db.trace) then return end
    ns.Trace(tag, rule, decision, n, table.concat(win.seq, " ", 1, win.seqN))
end

local function WindowTail()
    return win.typed and K.TYPED_TAIL or K.WF_TAIL
end

local function Owned(start, t)
    return t ~= nil and (start - t) <= K.LINK_BEFORE and (t - start) <= K.LINK_AFTER
end

-- The hits of a burst that are the swing's own, without those of its extra attacks (ExtraAttack):
-- up to one hit each of those that came after the sign of them.
local function Heard(burst)
    local from = burst.extraFrom
    if not from then return burst.total end
    return burst.total - math.min(burst.extraMax, math.max(0, burst.total - from))
end

-- Whether a swing since the seal that is up was last cast landed with it before this burst's
-- swing: it had a Holy hit of its own. Copies of the seal before go off at the first landed swing
-- after the change (Unsealed Wrath, measured in game); once one has, none of them is left, and
-- more hits than the seal that is up makes at a later swing are something else: an extra
-- attack's (Windfury), whose swing hits with that seal again. Counted from its last cast, not from
-- the change the addon saw: a recording that began with another seal up than the addon knew
-- recast the seal it took for up. By a hit, not by the swings counted as landed: a
-- swing whose miss came too late to be told is taken for landed.
local function SealSwungBefore(burst)
    local at, swing, landed = state.sealCastAt, burst.swing, state.sealSwing
    if not (at and swing) then return false end
    -- The burst's own swing may be the last to have landed by now: the one before it, then.
    if landed and landed >= swing - K.SAME_FRAME then landed = state.sealSwingBefore end
    return landed ~= nil and landed >= at and landed < swing - K.SAME_FRAME
end

-- The release this burst belongs to: the one an attack just made, given to one burst only.
local function ReleaseOf(burst)
    if burst.release then return burst.release end
    -- A cast's hit already arrived before this swing, even when both share a timestamp. A
    -- later Command proc reclassifies the old burst before the swing's hits arrive.
    if burst.atCast and state.swingAt and state.swingAt >= burst.start then return nil end
    local release = burst.releaseCandidate
    if release and release.target ~= burst.target then return nil end
    if release and not release.used then
        local lag = burst.start - release.at
        -- A cast of the player's after the swing owns what follows it: Judgement, Holy Strike. One in
        -- the very frame of the swing is a proc of it (Strength of Stone, seen in game with the
        -- copies 0.1 s later), and Judgement's own hit comes in the frame of its cast anyway.
        local cast = state.castAt and state.castAt > release.at + K.SAME_FRAME
        -- In a group hits a moment later may be anyone's, unless the player's own lines said whose.
        local late = burst.sure and K.HIT_LAG_SURE or (ns.InGroup() and K.PROC_LAG or K.HIT_LAG)
        if lag >= -K.SAME_FRAME and lag <= (cast and K.SAME_FRAME or late) then
            release.used = true
            burst.release = release
            if not state.claimedCopies[release.seal] then state.claimedCopies[release.seal] = true; state.claimedSnap = nil end
        end
    end
    return burst.release
end

-- Whether Command, the seal that is up, procced into this burst. One proc, one burst: the first to
-- start with the proc or shortly after it.
local function ProcOf(burst)
    local proc = state.commandAt
    if not burst.proc and proc and proc ~= state.commandUsed then
        local lag = burst.start - proc
        local complete = burst.release and burst.release.seal.always and burst.release.by.chance
            and burst.total == K.STACK_MAX + 1 and not burst.extraFrom
            and burst.record == state.swingRecord
        if (lag >= -K.SAME_FRAME or (complete and lag >= -K.PROC_LAG)) and lag <= K.PROC_LAG then
            burst.proc, state.commandUsed = proc, proc
        end
    end
    return burst.proc ~= nil
end

-- Whether that proc was avoided: a dodge or parry in its frame (Result). Command's proc is an attack
-- of its own; avoided, it did no damage, and none of the burst's hits is its (seen as three
-- copies of Righteousness going off beside a parried proc).
local function TargetHasStamp(target, field, at, window)
    local list = target and target[field]
    if not list then return false end
    local tol = window or 0
    for i = 1, #list do
        local ts = list[i]
        if ts >= at and ts - at <= tol then return true end
    end
    return false
end

local function ProcAvoided(burst)
    local proc, avoided = burst.proc, state.procAvoided
    if not (proc ~= nil and avoided ~= nil and avoided - proc >= -K.SAME_FRAME and avoided - proc <= K.PROC_LAG) then
        return false
    end
    -- A confirmed Windfury Totem miss in the same window must not cancel a Seal of Command proc
    -- when Command itself either had no miss CD there or positively landed in a later non-missed frame.
    if TargetHasStamp(burst.target, "totemCdAts", avoided, 0) then
        if not TargetHasStamp(burst.target, "cmdCdAts", avoided, 0) then return false end
        for _, hit in ipairs(burst.hits or {}) do
            local f = hit.frame
            if f and f.at > avoided and not f.missed and f.hits > 0 and f.has and f.has.C then return false end
        end
    end
    return true
end

-- Whether the burst came of a swing: it began with an own swing, and no cast of the player's came
-- between that swing and it. Only a swing stores and sets off copies; a cast's Holy hit beside
-- another one in its frame (Retribution Aura, whose damage has no line) is no copy. Seen against
-- the server's combat log: Holy Strike or Judgement with the aura in their frame was
-- shown four times as a copy of Command that was not counted along.
local function AtSwing(burst)
    -- Without the swing event nothing is known of swings: as before.
    if ns.registered and ns.registered.PLAYER_SWING == false then return true end
    local swing, cast = burst.trailed or burst.swing, state.castAt
    if not (swing and Owned(burst.start, swing)) then return false end
    local closeJudgement = burst.judgement and burst.judgement.closeSeparate and burst.judgementResolved
    local closed = burst.closedBeforeCast
    local closedBefore = closed and closed.hits == burst.total and closed.lastAt == burst.lastAt
    return not (cast and cast >= swing - K.SAME_FRAME and cast <= burst.start + K.SAME_FRAME
        and not (closeJudgement and cast == burst.judgement.at)
        and not (closedBefore and cast > burst.lastAt))
end

-- Whether copies may have been stored that the addon did not count: no swing with a seal known was
-- counted before this burst's (a reload, a login, a recording begun with copies up). Once one was,
-- every swing since is counted, and copies that none of them stored are not there: more hits than
-- the seal that is up makes are then something else's (Retribution Aura beside a proc of
-- Command, without the lines shown as a copy that was not counted along).
local function Uncounted(burst)
    if state.sealCastAt and burst.start - state.sealCastAt > K.STACK_TIME then return false end
    -- The seal cast again, or the one before it never known (a recording begun before any seal
    -- was): the copies of the seal before were stored by swings that were not counted.
    local swing, from = burst.trailed or burst.swing, state.countedFrom
    -- A same-seal cast only leaves the history before that cast uncertain.
    -- Its matching Echo can discharge that history on the first swing; keep
    -- that swing eligible even when the Echo arrives before its damage.
    if state.recast and state.sealCastAt and burst.start - state.sealCastAt <= K.STACK_TIME
        and not (state.recastSwing and swing and state.recastSwing < swing - K.SAME_FRAME) then return true end
    if not (state.sealBefore and state.beforeSure) then
        if not (state.recastSwing and swing and state.recastSwing < swing - K.SAME_FRAME) then return true end
    end
    return not (from and swing and from < swing - K.SAME_FRAME)
end

-- Works out what the burst is made of and writes it into its payload:
--   command       hits that are Command's
--   stacks        copies of Command that were stored when they went off, where that is known
--   lone          Command is the seal that is up: its own proc, if any, and nothing to show
--   plain         ... unless stored copies of a seal that always hits went off with that swing: their
--                 damage is shown as it is, without a count
--   own           hits at the end of a plain burst that are Command's own proc, shown apart below
--   restN         hits that are the active seal's own (Righteousness), shown apart
--   restFirst     ... and whether they come first; else last
--   ownFirst      plain: whether Command's own proc comes before the copies; else last
--                 The order in the frame is the server's, and it is not fixed: in a combat log's
--                 recorded releases with both seals the copies came first in 12 of 14, the active
--                 seal's own hit first in the other two. The client tells it:
--                 SPELL_UPDATE_COOLDOWN names the seals' hits (25736 or a rank's, 20424) after them, in the server's order
--                 (14 of 14, both ways; SealFirst). Missing order is not a default.
--   heard         hits of the burst that are the swing's own (no extra attack's): what is shown
--   generic       Command has no part in it: any seals, counted together as before
--   whiff         enough stored copies of Command, and not one of them went off
--   icon, rest    Command's icon (generic: the stored seal's), and the icon of the other hits
--   lines, away   hits whose own hit on the target never came, by their lines, behind the others
--                 (diagnostic replay), and whether the target is gone
-- Which of the two seals the client named first after a swing (D.OnSealCooldown): "C" or "R".
local function SealFirst(swing, record)
    if record and record.at == swing then return record.sealFirst end
    if swing and state.cdSwing == swing then return state.cdFirst end
end

-- Cooldowns preserve the first occurrence of each spell within a swing's batch.
-- Keep Judgement separate from both seals; its cast event alone says neither
-- that it landed nor which of the Holy amounts belongs to it.
local function HolyNamed(now, which, targetRecord)
    local record = targetRecord or state.swingRecord
    if not record or now - record.at < 0 then return end
    local lateJ = which == "J" and state.judgement and state.judgement.record == record
        and now >= state.judgement.at and now - state.judgement.at <= K.HIT_LAG_SURE
        and record.firstBurst and not record.firstBurst.published
        and now <= record.firstBurst.start + K.HIT_LAG_SURE
    if now - record.at > K.HIT_LAG_SURE and not lateJ then return end
    if not targetRecord and record.target ~= state.target and record.lostAt ~= now then return end
    record.holyOrder = record.holyOrder or {}
    for _, named in ipairs(record.holyOrder) do if named == which then return end end
    record.holyOrder[#record.holyOrder + 1] = which
end

-- Pigeonhole check: true when a later Holy frame contains more unnamed Holy hits than
-- non-seal cooldown names (e.g. Exorcism/Holy Strike/Judgement). Keeps fix7's Exorcism
-- + duplicate GCD seal callbacks intact (1 > 1 == false) while catching real late Command
-- copies even when another Holy cooldown shares the frame (1 > 0 or 2 > 1 == true).
local function FrameHasUncoveredSealHit(lf)
    if not lf then return false end
    local total = lf.totalUnnamedHits or 0
    if total <= 0 then return false end
    local other = 0
    for _, k in ipairs(lf.names or {}) do
        if k ~= "C" and k ~= "R" and k ~= "T" and k ~= "j" and not (lf.hitNames and lf.hitNames[k])
            and not (lf.missNames and lf.missNames[k]) then
            other = other + 1
        end
    end
    return total > other
end

local function FrameHasOtherName(lf)
    if not lf then return false end
    for _, k in ipairs(lf.names or {}) do
        if k ~= "C" and k ~= "R" and k ~= "T" then return true end
    end
    return false
end

-- Forever's spell data supplies nominal flight time: Hammer range30/speed35,
-- Holy Wrath radius20/speed20. Add the normal delivery allowance, not a claim
-- of a measured client maximum. Area casts resolve separately for each target
-- epoch: one target's result cannot settle another target's projectile.
local function HolyResolved(cast, target)
    return cast.resolved or (cast.area and cast.resolvedTargets and cast.resolvedTargets[target])
end
local function ResolveHoly(cast, target)
    if cast.area then
        cast.resolvedTargets = cast.resolvedTargets or {}
        cast.resolvedTargets[target] = true
    else
        cast.resolved = true
        if cast.lineFrame and cast.name then cast.lineFrame.resolvedProjectile = cast.name end
    end
end
local function PendingHoly(cast, now)
    return not cast.resolved and now >= cast.at
        and now - cast.at <= (cast.projectile or 0) + K.HIT_LAG_SURE
end

-- One owned Holy result followed by its sole spell name can be accounted
-- for separately. A miss, another possible source or an earlier callback
-- without a result leaves the amount's identity open.
-- Judgement delivers both its recharge (20271, "j") and its damage spell ("J")
-- in the hit's frame in Forever captures; paired
-- behind the single hit they still describe only that Judgement result.
local function IndependentHolyFrame(frame, name, commandDodgeAt)
    if not name or not frame or frame.hits ~= 1 or frame.covered ~= 1
        or frame.changedTarget or frame.missed or not frame.has[name] then return false end
    if frame.hitNames then
        for k in pairs(frame.hitNames) do
            if k ~= name then return false end
        end
    end
    local sameFrameJudgement = name == "J" and frame.has.j and #frame.names == 2
        and frame.judgementCovered == 1 and frame.unnamedHits == 0
    if not sameFrameJudgement and (frame.unbacked or #frame.names ~= 1) then return false end
    for waiting, entry in pairs(frame.waiting or {}) do
        -- A proven earlier Command dodge remains in namePending until
        -- the next Holy result. Only the Totem resolver can account for it.
        local settled = commandDodgeAt and entry.at == commandDodgeAt and entry.missed and waiting == "C"
        if not settled and (entry.missed or (waiting ~= name and not (name == "J" and waiting == "j"))) then
            return false
        end
    end
    return true
end

-- A settled instant result in an earlier frame cannot compete with this
-- swing. A miss also needs uninterrupted own-miss evidence and no other
-- pending spell or ground effect that could have owned the opaque result.
local function PriorInstantResult(cast, now, casts, previousSwing)
    local f = cast.frame
    if not f or f.at >= now or f.changedTarget or cast.missCoverageLost or not ns.spellMissLines then return false end
    for _, other in ipairs(casts) do
        if other ~= cast and (other.area or other.target == cast.target)
            and PendingHoly(other, f.at) and not HolyResolved(other, cast.target) then return false end
    end
    if IndependentHolyFrame(f, cast.name) then return true end
    if f.missCount ~= 1 or f.hits ~= 0 or f.lines ~= 0 or #f.names ~= 1 or not f.has[cast.name]
        or Consecration.Active(f.at) or Consecration.Near(f.at)
        or (previousSwing and math.abs(f.at - previousSwing) <= K.SEAL_LAG) then return false end
    for name in pairs(f.waiting or {}) do if name ~= cast.name then return false end end
    return true
end

local function LateTotemSealFrame(record, frame)
    if not (record and record.lateCasts and frame and IndependentHolyFrame(frame, "R")
        and state.seal and state.seal.always and state.sealSure) then return false end
    local target = record.target
    local cds = target and target.totemCdAts
    if not cds then return false end
    for _, cast in ipairs(record.lateCasts) do
        if cast.melee or cast.id == 20271 then
            for i = 1, #cds do
                local tAt = cds[i]
                if tAt >= cast.at and tAt - cast.at <= K.PROC_LAG and frame.at > tAt and frame.at - tAt <= K.SEAL_LAG then
                    for _, e in ipairs(state.physLines or {}) do
                        if e.target == target and e.verified and (e.kind == "totem" or e.kind == "free")
                            and math.abs(e.at - tAt) <= K.SAME_FRAME then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

-- Each later hit needs its own separate spell frame or possible Holy cast.
-- A cast after the hit or already spent elsewhere cannot cover it.
local function IsConsOnlyTickFrame(frame)
    if not (frame and frame.consOnlyTick and frame.hits == 1
        and not frame.missed and not frame.changedTarget
        and frame.has.T and not frame.has.C and not frame.has.R
        and not FrameHasOtherName(frame)) then return false end
    for waiting, entry in pairs(frame.waiting or {}) do
        if entry.missed or waiting ~= "T" then return false end
    end
    return true
end

local function LateHitsCovered(record, fromCast)
    if not record or not record.lateTargetFrames then return true end
    local casts, index = record.lateCasts, 1
    -- Without continuous miss coverage, a cast and its cooldown say
    -- nothing about whether its spell hit. Positively identified spell hits
    -- never enter lateTargetFrames; only anonymous amounts need this proof.
    local covered = ns.linesOn and ns.spellMissLines and not record.missCoverageLost
        and (record.target == state.target or record.target == state.prevTarget)
    for _, frame in ipairs(record.lateTargetFrames) do
        -- An earlier hit (e.g. Windfury's separately handled seal) was never
        -- attributed to this later cast. Only recheck that attribution here.
        local afterCast = not fromCast or frame.at >= fromCast
        local remaining = afterCast and frame.totalUnnamedHits or 0
        if covered and (IndependentHolyFrame(frame, "T")
            or IsConsOnlyTickFrame(frame)
            or LateTotemSealFrame(record, frame)) then remaining = 0 end
        for _ = 1, remaining do
            local cast = casts and casts[index]
            while cast do
                if cast.at > frame.at then return false end
                local name = cast.id == 20271 and "J" or cast.name
                -- In the same instant cast frame, or for a named Judgement
                -- result inside its existing delivery window, account for
                -- what the frame itself proves. The cast may already have
                -- been settled by its dedicated result handler.
                local named = covered and IndependentHolyFrame(frame, name)
                    and (cast.at == frame.at
                        or (name == "J" and frame.at - cast.at <= K.HIT_LAG_SURE)
                        or (cast.id ~= 20271 and not HolyResolved(cast, record.target)
                            and not (cast.frame and cast.frame.missed)
                            and PendingHoly(cast, frame.at)))
                if named or (not HolyResolved(cast, record.target) and PendingHoly(cast, frame.at)) then
                    -- A cooldown may name a resisted instant cast while a
                    -- delayed copy kills the target. Without a readable spell
                    -- result, keep both possibilities within the seal window.
                    if record.targetDead and frame.at - record.at <= K.SEAL_LAG and cast.id ~= 20271 then return false end
                    if not named then
                        if cast.requireNamed then return false end
                        -- A melee finisher in its own cast frame after the
                        -- ordinary seal window can finish the pull.
                        local finishingStrike = cast.melee and cast.at == frame.at and frame.at - record.at > K.HIT_LAG
                        if not covered and not finishingStrike then return false end
                        if cast.at ~= frame.at and not cast.projectile and cast.id ~= 20271 then return false end
                    end
                    break
                end
                index = index + 1
                cast = casts[index]
            end
            if not cast then return false end
            index = index + 1
        end
    end
    return true
end

local function LateSealRevoked(record)
    if not record then return false end
    if record.explicitLateSeal or (record.lateCasts and not LateHitsCovered(record, record.lateCasts[1].at)) then return true end
    -- An unmatched miss (including one delivered before its cast) and a
    -- later unnamed Holy hit can be the spell and
    -- the seal in either order. A cooldown names the spell even on a miss.
    if record.unmatchedLateMiss then
        for _, frame in ipairs(record.lateTargetFrames or {}) do
            if (frame.totalUnnamedHits or 0) > 0 then return true end
        end
    end
    local hasCd = record.lateSealCds
    if not hasCd and record.latePostTabCds then
        for _, cf in ipairs(record.latePostTabCds) do
            if FrameHasUncoveredSealHit(cf) or (cf.totalUnnamedHits or 0) == 0 or not FrameHasOtherName(cf) then
                hasCd = true
                break
            end
        end
    end
    if not hasCd then return false end
    for _, lf in ipairs(record.lateTargetFrames or {}) do
        if FrameHasUncoveredSealHit(lf) and not LateTotemSealFrame(record, lf) then return true end
    end
    return false
end

-- A later, separately delivered Judgement cannot change a completed seal batch.
-- Require both seal names before the cast, then one owned Holy result and its
-- Judgement name in a distinct frame. Recheck at publication: another result,
-- cast, target or swing before the deadline revokes this narrow exception.
local function LaterJudgementSeparate(burst)
    local cast = burst.judgement
    local settledKill = cast and cast.settledOnKill == true and cast.record and cast.record.targetDead == true
        and state.target ~= cast.target
    local due = burst.start + (burst.sure and K.HIT_LAG_SURE or K.HIT_LAG)
    local inFlightNearDeadline = cast and cast.lateBurst == burst and not cast.named
        and not cast.result and ((cast.explicitHits or 0) + (cast.rangeHits or 0)) == 0
        and not (cast.record and cast.record.lateTargetFrames)
        and due - cast.at <= 0.03
    if not (cast and cast.lateBurst == burst and (cast.named or inFlightNearDeadline)
        and not cast.avoided and not cast.interrupted
        and (settledKill or (state.castAt == cast.at and state.target == cast.target and state.swingRecord == cast.record))
        and not LateSealRevoked(cast.record)
        and burst.lastAt < cast.at - K.BURST_GAP) then
        return false
    end
    local order = cast.record and cast.record.holyOrder
    if not order then return false end
    if inFlightNearDeadline then
        if Consecration.ClosedHitsMatch(burst, cast.record) and #order == 2
            and ((order[1] == "C" and order[2] == "R") or (order[1] == "R" and order[2] == "C")) then
            return true
        end
        if cast.onlyC and #order == 1 and order[1] == "C" and burst.total == 1 and burst.proc
            and not burst.release and burst.payload and burst.payload.lone and burst.payload.command == 1 then
            return true
        end
        if cast.onlyR and #order == 1 and order[1] == "R" and burst.total == 1 and not burst.proc
            and burst.payload and burst.payload.command == 0 then
            return true
        end
        return false
    end
    local result = cast.result
    local directHits = (cast.explicitHits or 0) + (cast.rangeHits or 0)
    local separateResult = (result and directHits == 0 and result ~= burst
        and (state.burst == result or (settledKill and (state.burst == nil or state.burst.target ~= cast.target)))
        and result.start >= cast.at and result.start - cast.at <= K.HIT_LAG_SURE and result.atCast
        and result.total == 1 and result.sure and result.typed and not result.unowned
        and not result.extraFrom and not result.sourceConflict and not result.countConflict
        and (not result.consRisk or (not burst.freshGround and IndependentHolyFrame(result.hits[1].frame, "J"))))
        or (directHits == 1 and not result
            and (state.burst == burst or (settledKill and (state.burst == nil or state.burst.target ~= cast.target))))
    if not separateResult then return false end
    if Consecration.ClosedHitsMatch(burst, cast.record) then
        if #order == 3 and order[3] == "J"
            and ((order[1] == "C" and order[2] == "R") or (order[1] == "R" and order[2] == "C")) then
            return true
        end
        if directHits == 1 and #order == 2
            and ((order[1] == "C" and order[2] == "R") or (order[1] == "R" and order[2] == "C")) then
            return true
        end
    elseif cast.onlyC and burst.total == 1 and burst.proc and not burst.release
        and burst.payload and burst.payload.lone and burst.payload.command == 1 then
        if (#order == 2 and order[1] == "C" and order[2] == "J")
            or (#order == 1 and order[1] == "C" and (directHits == 1
                or IndependentHolyFrame(result and result.hits[1].frame, "J"))) then
            return true
        end
    elseif cast.onlyR and burst.total == 1 and not burst.proc
        and burst.payload and burst.payload.command == 0 then
        if (#order == 2 and order[1] == "R" and order[2] == "J")
            or (directHits == 1 and #order == 1 and order[1] == "R") then
            return true
        end
    end
    return false
end

local function SeparateJudgement(burst)
    local cast = burst.judgement
    if not cast then return burst end
    if cast.lateBurst then return LaterJudgementSeparate(burst) and burst or false end
    if cast.separate then burst.judgementRemoved = true; return burst end
    local index
    if cast.adjacent then
        -- A Judgement pressed just after a swing can land in its own
        -- frame before the seals. Keep its amount out only with one owned
        -- line, one target hit and its own trailing name in that frame.
        local frame = burst.hits[1] and burst.hits[1].frame
        if not cast.named or cast.ambiguous or burst.extraFrom or burst.lines or burst.target ~= cast.target or not frame
            or frame.at < cast.at or frame.at >= ns.Now() or frame.hits ~= 1 or frame.lines ~= 1
            or frame.judgementCovered ~= 1 or frame.missed
            or #frame.names ~= (frame.has.j and 2 or 1) or burst.hits[1].seal then return false end
        for name, entry in pairs(frame.waiting or {}) do
            if (name ~= "J" and name ~= "j") or entry.missed then return false end
        end
        index = 1
    else
        if cast.avoided then return burst end
        if not cast.named then return false end
        if burst.judgementRemoved then return burst end
        -- A Judgement cast strictly after a single named seal hit in an earlier frame
        -- (within BURST_GAP, e.g. +18 ms) can still be stripped when its own hit landed
        -- in a distinct, independently named Judgement frame at/after the cast.
        local closeSeparate = cast.ambiguous and cast.mark == 1 and burst.total == 2
            and not burst.extraFrom and not burst.lines and burst.target == cast.target
            and burst.hits[1] and burst.hits[2]
            and burst.hits[1].frame and burst.hits[2].frame
            and burst.hits[1].frame.at < cast.at and burst.hits[2].frame.at >= cast.at
            and IndependentHolyFrame(burst.hits[2].frame, "J")
            and (IndependentHolyFrame(burst.hits[1].frame, "C") or IndependentHolyFrame(burst.hits[1].frame, "R"))
        if cast.ambiguous and not closeSeparate then return false end
        if closeSeparate then
            cast.closeSeparate = true
            index = 2
        else
            if burst.extraFrom or burst.lines or burst.target ~= cast.target or burst.total < 1 then return burst end
            local order = cast.record.holyOrder or {}
            local sole = burst.total == 1 and #order == 1 and order[1] == "J"
            if not sole and (burst.total < 2 or #order < 2) then return burst end
            if order[1] == "J" then index = 1 elseif order[#order] == "J" then index = burst.total end
            -- A named interleaved Judgement has no known amount index. An amount
            -- already present before the cast must also stay in the input.
            if not index then return false end
            if index <= cast.mark or index > #burst.hits then return burst end
        end
    end
    -- Keep the actual input intact until publication. A later named seal can
    -- turn today's edge into an interleaving; it must invalidate this view,
    -- not reuse a permanently removed amount and the old classification.
    local view = {}
    for k, v in pairs(burst) do view[k] = v end
    view.hits, view.total, view.judgementRemoved, view.crit = {}, burst.total - 1, true, false
    for i, hit in ipairs(burst.hits) do
        if i ~= index then
            view.hits[#view.hits + 1] = hit
            view.crit = view.crit or hit.crit
        end
    end
    return view
end

local function Classify(burst, p)
    -- Reclassification revisits evidence, never the player's newer seal.
    -- The attack context survives later casts, callbacks and target changes.
    local seal, before, sealAt = burst.seal, burst.sealBefore, burst.sealAt
    local first = SealFirst(burst.trailed or burst.swing, burst.record)
    -- The seal before only counts for as long as its copies can still be stored.
    if before and not (sealAt and burst.start - sealAt <= K.SEAL_MEMORY) then before = nil end
    local release = ReleaseOf(burst)
    if release then seal = release.by end
    p.sourceSeal, p.activeSeal = release and release.seal or before, seal
    local total = Heard(burst) + (burst.lines and #burst.lines or 0)
    p.count, p.crit, p.lines, p.away, p.heard = total, burst.crit, burst.lines, burst.away, Heard(burst)
    p.stacks, p.lone, p.plain, p.generic, p.whiff, p.rest, p.own, p.restN = nil, false, false, false, false, nil, 0, 0
    p.restFirst, p.ownFirst = first == "R", first == "C"
    p.inputCount = total -- before any legacy diagnostic Holy-cast truncation
    p.exactSplit, p.renderHits = nil, nil
    p.name = nil   -- plain: the name of the seal whose copies went off, for the message's second row
    if release and release.seal.chance then
        -- CD order identifies neither a landed spell nor the killing spell.
        -- Keep the ordinary split tentative until Publish has ruled out a
        -- truncated/ambiguous killing batch. Never relabel its last hit here.
        local always = seal and seal.always
        p.command = math.max(0, total - (always and 1 or 0))
        p.restN = always and 1 or 0
        p.stacks = math.min(K.STACK_MAX, math.max(release.n, p.command))
        -- A copy that went off and was dodged or parried did no damage either: shown as silent all
        -- the same, as nothing came of the release.
        p.whiff = p.command == 0 and release.n >= K.WHIFF_STACKS
        p.icon, p.rest = release.seal.icon, always and seal.icon or nil
    elseif seal and seal.chance then
        p.command = (ProcOf(burst) and not ProcAvoided(burst)) and 1 or 0
        -- The later proc belongs to the extra attack's separate card.
        if burst.totemCommand then p.command = 0 end
        if release and release.seal.always then
            -- A target's MISS can be Vindication or somebody else's attack, not
            -- Command. Four seal hits cannot all be stored copies: the server caps them at three.
            -- Below that bound the missed proc remains ambiguous; keep the existing inference.
            if total > K.STACK_MAX and ProcOf(burst) then p.command = 1 end
            -- Never more copies than can have been stored. A Holy hit beyond them is another of the
            -- player's own in the release's frame: in a clip checked against the server log,
            -- Holy Strike cast with the swing, three copies of Righteousness (207, 104, 103), then
            -- its hit (248), shown as a fourth copy. Beyond three always; beyond the copies counted
            -- only with a spell of an instant Holy hit cast after the swing event in its frame
            -- (D.OnSpellcast, holyCastAt), one hit at most: the count alone is no bound (server log:
            -- three went off, two were counted, the first swing after the change having
            -- shown no hit of its own). Where that cast's event came behind every hit but one, that
            -- one is its own (Command's proc, four seal hits, Judgement, its hit; the
            -- server's RRRC), and it is the one left out. Where the cast came before more of them,
            -- its hit may be any (the server sends it as often first as last): the
            -- last is left out where Command did not proc, the count coming out right, and nothing
            -- where it did, whose amount stands by its place (seen with Holy Strike,
            -- three copies, Command's 317), as before.
            if not burst.lines then
                local copies = p.heard - p.command
                local over = copies - K.STACK_MAX
                if not burst.judgementRemoved and state.holyCastAt == release.at and not Uncounted(burst) then
                    over = math.max(over, math.min(1, copies - release.n))
                end
                local mark = burst.castMark
                local certain = mark ~= nil and burst.total - mark == 1
                if p.command > 0 and not certain then over = 0 end
                if over > 0 and copies - over >= 1 then
                    p.heard, p.count = p.heard - over, p.count - over
                    ns.Trace("CAP", over, release.n)
                end
            end
            p.plain, p.icon, p.name = true, release.seal.icon, release.seal.name
            p.own, p.rest = p.command, p.command > 0 and seal.icon or nil
        elseif total >= 2 and AtSwing(burst)
            and not (state.castAt and state.castAt >= burst.start - K.SAME_FRAME) and not SealSwungBefore(burst)
            and Uncounted(burst) then
            -- More hits than Command's own proc can make (one, and its spellcast may still be
            -- on its way), at a swing and with no cast of the player's that a hit could be of:
            -- copies went off that were not counted along. The count can slip; what is seen is
            -- shown, under the seal before.
            p.plain, p.icon = true, before and before.icon or seal.icon
            -- Named only where the seal before is known and always hits: guessed, the copies may be
            -- another seal's than the one taken for up, and "Command ×3" would claim
            -- the very event this addon is about.
            p.name = before and before.always and before.name or nil
            p.own, p.rest = p.command, p.command > 0 and seal.icon or nil
        else
            p.lone, p.icon = true, seal.icon
        end
    elseif release and release.seal.always and seal and seal ~= release.seal then
        -- Non-damaging seals discharge the stored family without adding a hit.
        -- Another always-hitting seal adds its own, separately identified hit.
        p.command, p.plain, p.icon, p.name = 0, true, release.seal.icon, release.seal.name
        p.own, p.rest = seal.always and 1 or 0, seal.always and seal.icon or nil
    elseif before and before.chance and total >= 2 and AtSwing(burst) and not SealSwungBefore(burst) and Uncounted(burst) then
        -- The copies were not counted along (a fresh login, a reload): Command is still the seal before.
        p.command, p.restN = total - 1, 1
        p.icon, p.rest = before.icon, seal and seal.icon or nil
    elseif before and before.chance then
        p.command = 0
        p.icon = before.icon
    else
        p.command, p.generic = 0, true
        p.icon = (before or seal) and (before or seal).icon or nil
    end
end

-- A concrete non-active seal identifies stored copies even after login or
-- expired memory. It cannot create the original stored denominator. Require
-- every amount to name one of exactly two seals, with at most one active hit.
local function IdentifyUncounted(burst, p)
    if burst.release or not burst.typed or p.lines or #p.hits == 0 then return end
    for _, hit in ipairs(p.hits) do
        if not hit.sourceSeal then return end
    end
    -- Fully concrete inputs must satisfy this source contract. A rejection
    -- must not fall through to the older count/order inference.
    if burst.extraFrom or (burst.record and burst.record.extra) then return false end
    local active, source = p.activeSeal, p.sourceSeal
    if not active then return false end
    for _, hit in ipairs(p.hits) do
        local seal = hit.sourceSeal
        if not (seal.chance or seal.always) then return false end
        if seal ~= active then
            if source and source ~= seal then return false end
            source = seal
        end
    end
    if not source or source == active then return false end
    local primary, secondary = {}, {}
    for _, hit in ipairs(p.hits) do
        local hits = hit.sourceSeal == source and primary or secondary
        hits[#hits + 1] = hit
    end
    if #primary == 0 or #primary > K.STACK_MAX or #secondary > 1 then return false end
    p.sourceSeal, p.stacks = source, nil
    p.lone, p.generic, p.whiff = false, false, false
    p.plain, p.icon, p.name = source.always == true, source.icon, source.always and source.name or nil
    p.command = source.chance and #primary or (active.chance and #secondary or 0)
    p.own, p.restN = p.plain and #secondary or 0, not p.plain and #secondary or 0
    p.rest = #secondary > 0 and active.icon or nil
    p.count, p.heard, p.inputCount = #p.hits, #p.hits, #p.hits
    p.exactSplit = true
    for _, hit in ipairs(secondary) do primary[#primary + 1] = hit end
    p.renderHits = primary
    -- Unknown denominator does not mean unbound copies. The observed source
    -- is already discharged even if its card is later held or invalidated.
    if not state.claimedCopies[source] then state.claimedCopies[source] = true; state.claimedSnap = nil end
end

-- Strength of Stone and active Command proc
-- together. The physical dodge says nothing about which proc missed. Recover
-- only when the observed R inventory cannot account for the last Holy hit.
local function FullRighteousnessRelease(burst, p, release, n)
    if not release or not release.landed or release.uncertain or release.seal.echo ~= 1311704
        or not release.by.chance or p.command ~= 0 or n ~= release.n + 1 or n ~= #p.hits
        or not burst.proc or burst.extraFrom or burst.consRisk or burst.tickTaken
        or burst.judgement or burst.targetLost or burst.ownKill then return false end
    local record, frame = burst.record, p.hits[1].frame
    if not record or record ~= release.record or record.echo ~= release.by.echo or record.extra
        or record.targetDead or record.ownKill or record.missCoverageLost or not ns.spellMissLines
        or not frame or frame ~= p.hits[n].frame or frame.at ~= burst.proc
        or state.procCastAt ~= frame.at or frame.missCount ~= 1 or frame.missNames
        or frame.waiting or frame.unbacked or frame.hits ~= n or #frame.names ~= 2
        or not frame.bothSeals or frame.firstSeal ~= "R" or frame.sealRecord ~= record
        or frame.sealNamedHits ~= n or record.sealFirst ~= "R" then return false end
    local proof = release.times.soundProof
    -- Across a reload the visible Echoes can be only a suffix of the stack.
    -- Its first swing must itself have discharged the previous family.
    if not (proof and proof[1] and proof[1].startedStack) then return false end
    for i = 1, release.n do
        local swing = proof[i]
        if not swing or swing.echo ~= release.seal.echo or not swing.copyLanded then return false end
    end
    return true
end

local NamedSeal
-- Keep the chronological inputs for diagnostics/replay. Only the renderer gets
-- a grouped view of those same opaque objects. Explicit spell identities outrank
-- indirect CD order; a partial identity must agree with any inferred split.
local function AssignSealHits(burst, p)
    if p.exactSplit and p.renderHits then return true end
    if not burst.typed or p.generic or p.lone or p.lines then return true end
    local release = burst.release
    if release and release.seal.always and release.by.always then
        -- Same-family seals have no distinct C/R cooldown ordering. Only
        -- concrete spell identity can separate the copies from the active hit.
        local primary, secondary = {}, {}
        for _, hit in ipairs(p.hits) do
            if hit.sourceSeal == release.seal then primary[#primary + 1] = hit
            elseif hit.sourceSeal == release.by then secondary[#secondary + 1] = hit
            else return false end
        end
        if #secondary > 1 then return false end
        p.own, p.command = #secondary, 0
        p.rest = #secondary > 0 and release.by.icon or nil
        p.heard, p.count = #p.hits, #p.hits
        p.exactSplit = true
        p.ownFirst = p.hits[1] and p.hits[1].sourceSeal == release.by
        for _, hit in ipairs(secondary) do primary[#primary + 1] = hit end
        p.renderHits = primary
        return true
    end
    local n = math.min(#p.hits, p.heard or #p.hits)
    local identified = not burst.extraFrom
    for _, hit in ipairs(p.hits) do identified = identified and (hit.seal == "C" or hit.seal == "R") end
    if identified then
        -- Legacy count caps cannot discard a positively identified Command
        -- hit accompanying three Righteousness copies without a proc callback.
        n = #p.hits
        p.heard, p.count = n, n
    end
    local c, r, complete = 0, 0, n == #p.hits
    for i = 1, n do
        local family = p.hits[i].seal
        if family == "C" then c = c + 1 elseif family == "R" then r = r + 1 else complete = false end
    end
    local source, active = p.sourceSeal, p.activeSeal
    if not complete and FullRighteousnessRelease(burst, p, release, n) then
        p.command, p.own, p.rest = 1, 1, release.by.icon
    elseif complete and source and active then
        if source.chance then
            if r > (active.always and 1 or 0) then return false end
            p.command, p.restN = c, r
            p.rest = r > 0 and active.icon or nil
            p.whiff = c == 0 and release ~= nil and release.n >= K.WHIFF_STACKS
        elseif source.always and active.chance then
            if c > 1 then return false end
            p.command, p.own = c, c
            p.rest = c > 0 and active.icon or nil
        end
        p.exactSplit = true
    end
    local secondary = p.plain and (p.own or 0) or (p.restN or 0)
    local mainFamily = p.plain and "R" or "C"
    local otherFamily = p.plain and "C" or "R"
    local first = SealFirst(burst.trailed or burst.swing, burst.record)
    -- Behind stored Righteousness Command's own hit is always the last (server logs of December 2026:
    -- 365 of 365 without an extra attack; client recordings: 52 of 52). Its name often comes
    -- first all the same, with the proc's cast: that order put each amount under the other seal.
    local commandLast = source and active and source.echo == 1311704 and active.chance == true and not burst.extraFrom
    if not complete and secondary > 0 and secondary < n then
        -- Command's proc cast can name Command before either seal lands. When this
        -- entire group has its own pair of trailing callbacks, use their order.
        -- Some recorded swings instead deliver the pair before the amounts.
        local frame = p.hits[1].frame
        if frame and frame == p.hits[n].frame then
            -- A dodged/parried Command copy before the first landed hit emits CD 20424 before R,
            -- so C-first cooldown order cannot prove landed hit order there (seen in LBRS).
            -- Late resists after landed copies and R-first order stay valid.
            if frame.missedBeforeHit and (first == "C" or frame.firstSeal == "C") then return false end
            if not frame.missed and frame.hits == n and frame.sealRecord == burst.record
                and frame.sealNamedHits == n and frame.bothSeals then
                first = frame.firstSeal
            elseif first == "C" and burst.proc and burst.record and burst.record.sealFirstBeforeHits
                and burst.record.commandCdFirst == burst.proc then
                return false
            end
        elseif first == "C" and burst.record and burst.record.missedBeforeHit then
            return false
        elseif first == "C" and burst.proc and burst.record and burst.record.sealFirstBeforeHits
            and burst.record.commandCdFirst == burst.proc then
            -- The first name was also the proc's cast. Without an independent
            -- hit order it cannot put Command's amount on either row.
            return false
        end
        if not first then return false end
        if commandLast then first = "R" end
    end
    local primaryHits, secondaryHits = {}, {}
    for i = 1, n do
        local hit = p.hits[i]
        local family = hit.seal
        if not complete then
            local otherFirst = first == otherFamily
            local isOther = otherFirst and i <= secondary or not otherFirst and i > n - secondary
            local inferred = isOther and otherFamily or mainFamily
            if family and family ~= inferred then return false end
            if secondary > 0 and secondary < n then
                -- A hit positively named to one seal family in its own trailing frame cannot be
                -- assigned to the opposite family (e.g. two R-only frames after a pre-swing Totem
                -- extra fabricating a 1/3 Command hit; seen in LBRS).
                local framed = NamedSeal(hit, ns.Now(), burst)
                if framed and framed ~= inferred then return false end
            end
            family = inferred
        end
        local target = family == mainFamily and primaryHits or secondaryHits
        target[#target + 1] = hit
    end
    if #secondaryHits ~= secondary then return false end
    for _, hit in ipairs(secondaryHits) do primaryHits[#primaryHits + 1] = hit end
    p.renderHits = primaryHits
    if complete then first = p.hits[1] and p.hits[1].seal end
    p.restFirst, p.ownFirst = first == "R", first == "C"
    return true
end

-- An identified hit or miss spends one matching cast on this target. Area
-- spells may still have a separate result on another target.
local function ResolveCastResult(now, spellID, target)
    target = target or state.target
    for _, cast in ipairs(state.pendingHolyCasts) do
        if cast.id == spellID and (cast.area or cast.target == target)
            and PendingHoly(cast, now) and not HolyResolved(cast, target) then
            ResolveHoly(cast, target)
            return true
        end
    end
end

-- Sample only while this attack still owns the current target epoch. A death
-- on the next target cannot complete the previous attack's observation.
local function ObserveTargetDeath(record)
    if not record or record.target ~= state.target then return end
    if record.targetDead then return true end
    local query = _G.UnitIsDead or _G.UnitIsDeadOrGhost
    if type(query) ~= "function" then return end
    local ok, dead = pcall(query, "target")
    if ok and Plain(dead) and type(dead) == "boolean" then
        if dead then
            record.targetDead = true
            -- This query names the current target epoch, not just the most
            -- recent swing. Preserve it for every still-open attack there.
            for _, pending in ipairs(state.sealPending) do
                local origin = pending.record
                if pending.target == state.target and origin and origin.target == state.target then
                    origin.targetDead = true
                end
            end
        end
        return dead
    end
end

local function MarkSurvived(now, burst)
    local record = burst and burst.record
    local order = record and record.holyOrder
    if not (burst and burst.owned and not burst.published and not burst.dropped
        and record and order and state.swingRecord == record and not burst.extraFrom
        and not LateSealRevoked(record)
        and burst.target == state.target and not burst.targetLost
        and not record.lostAt and not record.targetDead and not record.ownKill and not burst.ownKill
        and now > burst.lastAt + K.BURST_GAP) then return end
    local onlyR = #order == 1 and order[1] == "R" and burst.total == 1
        and not burst.proc and burst.payload and burst.payload.command == 0
    local onlyC = #order == 1 and order[1] == "C" and burst.total == 1 and burst.proc
        and not burst.release and burst.payloadValid
        and burst.payload and burst.payload.lone and burst.payload.command == 1
    local plainR = burst.release and burst.release.seal.always and burst.release.by.chance
        and not burst.release.uncertain and not burst.proc
        and #order == 1 and order[1] == "R" and burst.total == burst.release.n
        and burst.payloadValid and burst.payload and burst.payload.plain and (burst.payload.own or 0) == 0
    if not Consecration.ClosedHitsMatch(burst, record) and not onlyR and not onlyC and not plainR then return end
    if ObserveTargetDeath(record) == false then
        local snap = burst.aliveAfterClose
        if snap and snap.hits == burst.total and snap.names == #order
            and snap.lastAt == burst.lastAt and snap.onlyR == onlyR
            and snap.onlyC == onlyC and snap.plainR == plainR then return end
        burst.aliveAfterClose = { hits = burst.total, names = #order, lastAt = burst.lastAt,
            onlyR = onlyR, onlyC = onlyC, plainR = plainR }
    end
end

local function ScheduleAliveCheck(burst)
    if not burst or burst.published or burst.dropped or burst.aliveCheckAt == burst.lastAt then return end
    burst.aliveCheckAt = burst.lastAt
    local owner, epoch, target = state, state.sealEpoch, burst.target
    ns.After(K.BURST_GAP + 0.01, function()
        if state ~= owner or state.sealEpoch ~= epoch or burst.target ~= target then return end
        MarkSurvived(ns.Now(), burst)
    end)
end

-- What the game names. After an own spell's hit the client sends SPELL_UPDATE_COOLDOWN with that
-- spell, once per spell and frame, behind the hits; the amounts and the lines stay protected, the spell
-- ID does not. Held to the server's log for every own Holy hit of five recordings
-- (884 hits): a frame that named seals and nothing else that hits with Holy held seal hits only (310
-- hits), and none of the 538 hits of other spells stood in such a frame.
--
-- A single hit of the active seal at a landed swing can keep its card in the player's own ground
-- (SingleSeal). The hit has to be the burst's first, with exactly one Holy spell named in its
-- frame, the active seal's, behind it; no competing name waiting from a frame before (a callback can lead its
-- hit by a batch, about 0.1 s, in a frame with no line of the player's: Judgement at its cast, a
-- tick); and no later Holy name without its own result on the target, nor the other seal's name.
-- A nearby miss can also belong to Command. Releases use the trailing callback pair only to
-- assign already eligible amounts to their display rows (AssignSealHits).
K.NAME_WAIT = 0.3        -- a name with no line in its frame waits this long for its hit
K.NAME_KEPT = 1.0        -- frames kept this long: beyond a burst's deadline
-- A frame that is over: its names are delivered, or wait.
local function SettleFrame(f)
    if f.settled then return end
    f.settled = true
    local pending = state.namePending
    local names = f.names
    for i = 1, #names do
        local k = names[i]
        if f.lines > 0 then pending[k] = nil else pending[k] = { at = f.at, missed = f.missed } end
    end
    if f.lines > 0 and f.hits > 0 then
        -- An own hit came in it: whatever waited has had its frame.
        for k in pairs(pending) do if not f.has[k] then pending[k] = nil end end
    end
end

local function NameFrame(now)
    local f = state.nameFrame
    if f and f.at == now then return f end
    local pending = state.namePending
    if not pending then pending = {}; state.namePending = pending end
    local kept = state.nameFrames
    if not kept then kept = {}; state.nameFrames = kept end
    if f then SettleFrame(f) end
    local waiting
    for k, entry in pairs(pending) do
        if now - entry.at > K.NAME_WAIT then pending[k] = nil
        else waiting = waiting or {}; waiting[k] = entry end
    end
    -- lines: own SPELL_DAMAGE lines in it. hits: own Holy hits on the target in it.
    -- covered: how many of its hits had come when the last name did. The names stand behind the hits
    -- they are for (323 of 323 seal hits with a seal named in their frame, in the recordings); a hit
    -- behind every name of its frame is told by none of them.
    f = { at = now, names = {}, has = {}, lines = 0, hits = 0, unnamedHits = 0, covered = 0, waiting = waiting }
    state.nameFrame = f
    while kept[1] and now - kept[1].at > K.NAME_KEPT do table.remove(kept, 1) end
    kept[#kept + 1] = f
    return f
end

local SpellLine   -- below, with Windfury Totem's lines
function D.OnOwnSpellLine(now, event, rawSpell)
    if not ns.sealClass then return end
    -- What the line is, for the totem's attack (TotemLanded). The window tells it where it is kept
    -- (D.WinLine, just before this); without the window it is told here, for the seals alone.
    if state.lineTold then state.lineTold = false
    else state.lineKind, state.lineKindAt = SpellLine(now, "own", event, rawSpell), now end
    if event ~= "SPELL_DAMAGE" then return end
    local f = NameFrame(now)
    f.lines = f.lines + 1
    -- In Forever, a single-target Hammer of Wrath often delivers SPELL_DAMAGE in its own frame
    -- and UNIT_COMBAT (or PARTY_KILL) separately (seen in LBRS). Track its uncontested
    -- own damage line outside any open swing window so the later impact or same-frame kill
    -- can settle the projectile without ever letting a ground tick or AoE settle it.
    if rawSpell == nil then
        local record = state.swingRecord
        if not record or now - record.at > K.HIT_LAG_SURE then
            local only
            for _, cast in ipairs(state.pendingHolyCasts) do
                if PendingHoly(cast, now) and not HolyResolved(cast, state.target) then
                    if only then only = false; break end
                    only = cast
                end
            end
            if only and only.projectile and not only.area and only.target == state.target and now >= only.at then
                if f.lines == 1 and not only.lineAt then
                    only.lineCandidateAt = now
                    local competing = Consecration.Active(now) or Consecration.Near(now)
                        or (state.reactiveHolyUntil and now <= state.reactiveHolyUntil)
                        or (ns.ReactiveHolyRisk and ns.ReactiveHolyRisk()) or (ns.EyeWhy and ns.EyeWhy())
                    if not competing then
                        only.lineAt = now
                        if state.ownKillLineAt == now then ResolveHoly(only, only.target) end
                    end
                elseif f.lines > 1 and only.lineCandidateAt == now then
                    if only.resolvedOffTargetAt == now then
                        only.resolved, only.resolvedOffTargetAt = nil, nil
                        f.resolvedProjectile = nil
                    end
                    only.lineAt, only.lineCandidateAt, only.namedLine = nil, nil, nil
                end
            end
        end
    end
end

-- Losing a live log line or leaving combat breaks the evidence for any
-- still-open swing, even if observation resumes before its timer fires.
function D.LoseMissCoverage()
    for _, cast in ipairs(state.pendingHolyCasts) do cast.missCoverageLost = true end
    for _, burst in ipairs(state.sealPending) do
        if burst.record then burst.record.missCoverageLost = true end
    end
end

function D.OnOwnSpellMiss(now, spellID, destination)
    if not ns.sealClass then return end
    local previous = destination == "previous"
    local target = previous and state.prevTarget or state.target
    if previous and not state.prevTarget then return end
    local name = spellID and (spellID == 20271 and "J" or ns.HolyNamed(spellID, ns.SealHitKind(spellID)))
    if not previous then
        state.ownSpellMissAt = now
        local frame = NameFrame(now)
        frame.missed = true
        if frame.hits == 0 then
            frame.missedBeforeHit = true
            local record = state.swingRecord
            if record and record.target == target and not record.hitContext
                and now >= record.at and now - record.at <= K.HIT_LAG_SURE then
                record.missedBeforeHit = true
            end
        end
        frame.missCount = (frame.missCount or 0) + 1
        if name then
            frame.missNames = frame.missNames or {}
            frame.missNames[name] = true
        end
    end
    if not (spellID and ResolveCastResult(now, spellID, target)) then
        for _, burst in ipairs(state.sealPending) do
            local record = burst.record
            if record and record.firstBurst == burst and not burst.published and (not destination or record.target == target)
                and now > burst.lastAt + K.BURST_GAP and now - record.at <= K.HIT_LAG_SURE then
                record.unmatchedLateMiss = true
            end
        end
    end
    local cast = previous and state.pendingKillJudgement or state.judgement
    if name == "J" and cast and cast.target == target and now >= cast.at and now - cast.at <= K.HIT_LAG_SURE then
        cast.avoided = true
    end
end

function D.OnHolyNamed(now, which)
    if not ns.sealClass then return end
    local f = NameFrame(now)
    -- Castable direct Holy spells (Holy Strike, Hammer of Wrath, Exorcism, Judgement recharge "j")
    -- fire SPELL_UPDATE_COOLDOWN on key-press/GCD/cooldown-end without any cast or damage line
    -- (320+ times in the captures). Never let an uncast key-press poison NameFrame.
    if (which == "j" or which:sub(1, 2) == "o:") and f.hits == 0 and f.lines == 0 and not f.missed then
        local activeCast
        for _, cast in ipairs(state.pendingHolyCasts) do
            if PendingHoly(cast, now) and not HolyResolved(cast, state.target)
                and ((which == "j" and cast.id == 20271) or cast.name == which) then
                activeCast = true
                break
            end
        end
        if not activeCast then return end
    end
    f.covered = f.hits
    -- Judgement's recharge may follow an amount even if its damage callback preceded it.
    if which == "J" then f.judgementCovered = f.hits end
    if not f.has[which] then
        f.has[which] = true
        f.names[#f.names + 1] = which
        -- Each name needs its own earlier Holy hit on the target. A known hit supports only its
        -- own name; an unidentified hit can cover at most one. An off-target line covers neither.
        if not (f.hitNames and f.hitNames[which]) then
            if f.unnamedHits > 0 then f.unnamedHits = f.unnamedHits - 1
            else
                f.unbacked = true
                if f.hits == 0 and (which == "C" or which == "R" or which:sub(1, 2) == "o:") then
                    f.preHitNames = (f.preHitNames or 0) + 1
                end
            end
        end
    end
    -- A pure-Holy cooldown ending this frame without a totem CD clears any lingering physical-line
    -- candidate from that frame so a Consecration tick or Hammer line never pairs with a teammate's
    -- physical hit milliseconds later. Do not wipe when a second damage line (e.g. Windfury Totem)
    -- shares this frame before CD 10610 arrives.
    if state.physPending and state.physPending.at == now and state.physPending.kind ~= "totem"
        and f.lines <= 1 and not TargetHasStamp(state.target, "totemCdAts", now, 0) then
        state.physPending = nil
    end
    -- Consecration tick CD invalidates a same-frame projectile line candidate; the projectile's own
    -- cooldown strictly after its cast frame confirms it even while Consecration is active.
    for _, cast in ipairs(state.pendingHolyCasts) do
        if cast.projectile and not cast.area and cast.lineCandidateAt == now then
            if which == "T" then
                if cast.resolvedOffTargetAt == now then
                    cast.resolved, cast.resolvedOffTargetAt = nil, nil
                    f.resolvedProjectile = nil
                end
                cast.lineAt, cast.lineCandidateAt, cast.namedLine = nil, nil, nil
            elseif which == cast.name and now > cast.at and f.lines == 1 and not f.has.T and not f.missed then
                local cleanLine = cast.lineAt == now
                cast.lineAt, cast.namedLine, cast.lineFrame = now, true, f
                local cleanWaiting = true
                for waiting, entry in pairs(f.waiting or {}) do
                    if entry.missed or waiting ~= cast.name then cleanWaiting = false; break end
                end
                if state.ownKillLineAt == now or (f.hits == 1 and IndependentHolyFrame(f, cast.name)) then
                    if f.hits == 1 then cast.ucAt = now end
                    ResolveHoly(cast, cast.target)
                elseif cleanLine and f.hits == 0 and #f.names == 1 and cleanWaiting then
                    cast.resolvedOffTargetAt = now
                    ResolveHoly(cast, cast.target)
                end
            end
        end
    end
end

-- This checks frame names only, not hit identity or copy count. Callers
-- separately require a trailing name, waiting-name compatibility and bounds.
local function SealOnlyFrame(frame)
    if not frame or frame.missed or #frame.names == 0 then return false end
    for _, name in ipairs(frame.names) do
        if name ~= "C" and name ~= "R" then return false end
    end
    return true
end

-- "C" or "R" where the game told the hit that seal family's own beyond the doubts above; else nil.
NamedSeal = function(hit, now, burst, allowProcName)
    local f = hit.frame
    if not f or f.at >= now then return nil end -- its frame is not over
    local last = state.nameFrame
    if last and last.at < now then SettleFrame(last) end
    local early = allowProcName and #f.names == 0 and not f.missed
        and f.waiting and f.waiting.C and f.waiting.C.at == burst.proc
    local family, nextMatchedFrame
    if early then
        family = "C"
    elseif hit.order <= f.covered and #f.names == 1 and SealOnlyFrame(f) then
        family = f.names[1]
    elseif not burst.release and not burst.spellTotem and f.hits == 1 and f.lines == 1 and not f.missed then
        if #f.names == 1 and SealOnlyFrame(f) and f.preHitSeal == f.names[1] then
            family = f.names[1]
        elseif #f.names == 0 then
            -- Forever's client can split a single seal hit's CD into the immediately preceding Echo/proc
            -- frame (<= BURST_GAP, strictly at/after the swing) or the immediately following empty frame
            -- (<= SAME_FRAME). Accept only a sole unambiguous C/R name with no competing waiting/later names.
            local swingAt = burst.trailed or burst.swing
            if f.waiting then
                local onlyName, onlyEntry, count = nil, nil, 0
                for name, entry in pairs(f.waiting) do
                    count, onlyName, onlyEntry = count + 1, name, entry
                end
                if count == 1 and onlyName == "R" and not onlyEntry.missed
                    and swingAt and onlyEntry.at >= swingAt - K.SAME_FRAME
                    and f.at - onlyEntry.at <= K.BURST_GAP then
                    family = onlyName
                end
            end
            if not family then
                for _, frame in ipairs(state.nameFrames) do
                    if frame.at > f.at and frame.at < now and frame.at - f.at <= K.SAME_FRAME then
                        if frame.lines == 0 and frame.hits == 0 and not frame.missed
                            and #frame.names == 1 and (frame.names[1] == "C" or frame.names[1] == "R") then
                            family, nextMatchedFrame = frame.names[1], frame
                        end
                        break
                    end
                end
            end
        end
    end
    if not family then return nil end
    -- The same seal may be named at its proc before the hit and again behind
    -- it. That earlier name cannot introduce another Holy source. A waiting
    -- tick, cast or other seal still competes for this amount.
    if f.waiting then
        for name, entry in pairs(f.waiting) do
            if name ~= family or entry.missed then return nil end
        end
    end
    -- The miss can precede the hit or arrive a frame late. Start at the swing because the miss
    -- can precede the proc's own notification, and keep the existing proc-result tail.
    local missFrom = (burst.trailed or burst.swing or f.at) - K.SAME_FRAME
    local missUntil = math.max(f.at, (burst.proc or f.at) + K.PROC_LAG)
    for _, frame in ipairs(state.nameFrames) do
        if family == "C" and frame.missed and frame.at >= missFrom and frame.at <= missUntil then return nil end
        if frame.at > f.at and frame.at < now and frame ~= nextMatchedFrame then
            for i = 1, #frame.names do
                local k = frame.names[i]
                -- The other seal can be named late even beside a hit.
                -- An unsupported Holy name may also be this hit's, e.g. a tick named a frame late.
                -- A separate Totem hit has its own narrow, named post-attack frame.
                -- A ground callback outside its measured tick allowance cannot name that hit.
                local laterTick = k == "T" and (
                    (burst.spellTotem and frame.at - f.at > K.CONS_TICK)
                    or (frame.at - f.at > K.BURST_GAP and frame.hits >= 1
                        and not frame.missed and not frame.changedTarget
                        and not frame.has.C and not frame.has.R and not FrameHasOtherName(frame))
                )
                -- A manual cast > BURST_GAP after an already-captured seal hit (either a spell-totem
                -- seal or a settled closedBeforeCast burst) cannot name that earlier hit with its own
                -- cast-frame or off-target cooldown callback.
                local laterCastCd = frame.hits == 0 and k ~= "C" and k ~= "R" and k ~= "T"
                    and (k == "j" or k:sub(1, 2) == "o:") and (
                        (burst.spellTotem and burst.lateCastAt and frame.at >= burst.lateCastAt)
                        or (burst.closedBeforeCast and burst.record and burst.record.lateCasts
                            and not LateSealRevoked(burst.record)
                            and burst.closedBeforeCast.hits == burst.total
                            and burst.closedBeforeCast.lastAt == burst.lastAt
                            and burst.record.holyOrder and #burst.record.holyOrder == burst.closedBeforeCast.names
                            and frame.at > burst.lastAt + K.BURST_GAP)
                    )
                if laterCastCd and not burst.spellTotem then
                    local matchedLate = false
                    for _, lc in ipairs(burst.record.lateCasts) do
                        if lc.at > burst.lastAt + K.BURST_GAP and frame.at >= lc.at
                            and ((k == "j" and lc.id == 20271) or lc.name == k) then
                            matchedLate = true; break
                        end
                    end
                    laterCastCd = matchedLate
                end
                -- The later Judgement has its own proved result. Its
                -- recharge notification in the cast frame (or a proved same-frame
                -- j+J Judgement hit) names no earlier seal hit.
                local cast = burst.judgement
                local separateRecharge = cast and cast.lateBurst == burst and burst.judgementResolved
                    and ((k == "j" and frame.at == cast.at)
                        or ((k == "j" or k == "J") and frame.at >= cast.at and frame.at - cast.at <= K.HIT_LAG_SURE
                            and IndependentHolyFrame(frame, "J")))
                if k ~= family and not (laterTick or laterCastCd or separateRecharge)
                    and (k == "C" or k == "R" or frame.unbacked) then return nil end
            end
        end
    end
    return family
end

local function SeparateExtraCommand(burst, risk, distinct)
    if not risk.extra then return false end
    for _, other in ipairs(state.sealPending) do
        local record, p = other.record, other.payload
        -- The later proc owns a separately observed single hit on its extra
        -- swing. A cast, miss or new swing alone proves no such separation.
        if other ~= burst and record == risk.record and other.target == burst.target
            and other.proc and (distinct and other.proc ~= risk.at or not distinct and other.proc == risk.at)
            and other.start - other.proc >= -K.SAME_FRAME and other.total == 1
            and other.sure and other.typed and not other.unowned
            and other.payloadValid and p and p.lone and p.command == 1
            and not (other.extraFrom or other.reactiveRisk or other.consRisk or other.directRisk
                or other.sourceConflict or other.countConflict or other.judgement
                or record.castConflict or record.preCastTainted or record.preCastOverflow)
            and not (record.preCasts and #record.preCasts > 0)
            and (not other.hits[1].seal or other.hits[1].seal == "C") then return true end
    end
    return false
end

-- All seal procs (AllSeals.lua): whether the one hit of a burst that set off no copies is surely the
-- active seal's own, for its card. Returns that seal, or nil and why not. Not every own Holy hit at
-- the target is a seal's: recordings had Judgement, Holy Strike and Exorcism
-- shown as Righteousness this way (6 of 15 such cards in two recordings, by the
-- server's log). So: one hit, at an own white swing, with no own cast that has a Holy hit of its own
-- in that swing's frame or still on its way, and no tick of the ground in it. Command hits only with
-- its proc. A readable spell names the seal outright. In doubt no card.
local function SingleSeal(burst, p, record, beforeStrike)
    local seal = p.activeSeal
    if type(seal) ~= "table" or not (seal.always or seal.chance) then return nil, "no seal" end
    -- The totem's extra attack told with its place (TotemPosition): the hit before it is the swing's own,
    -- the one after it the extra attack's, and only the first is shown (Display.lua, heard).
    local totemExtra = burst.totemExtra and burst.extraFrom == 1 and burst.extraMax == 1 and burst.total == 2
    if p.lines or burst.lines or (burst.extraFrom and not totemExtra) or (record and record.extra) then return nil, "extra" end
    -- Another own swing within the hit window, before or after this one (an extra attack, a
    -- callback that may be either's): its hits and this one's can trade places.
    local swingAt, prevAt = burst.trailed or burst.swing, record and record.prevAt
    if (prevAt and swingAt and swingAt - prevAt <= K.HIT_LAG_SURE)
        or (swingAt and state.swingAt and state.swingAt > swingAt and state.swingAt - swingAt <= K.HIT_LAG_SURE) then
        return nil, "extra"
    end
    if beforeStrike then
        -- Keep the original burst for diagnostics. Display gets only the
        -- already landed hit, including its own crit flag.
        local hit = p.hits[1]
        p.hits, p.crit, p.inputCount = { hit }, hit.crit, 1
        return seal
    end
    local closeJudgement = burst.judgement and burst.judgement.closeSeparate and burst.judgementResolved
    if totemExtra then
        if #p.hits ~= 2 or (p.heard or 0) ~= 1 then return nil, "hits" end
    elseif closeJudgement then
        if #p.hits ~= 1 or (p.heard or 0) ~= 1 then return nil, "hits" end
    elseif burst.total ~= 1 or #p.hits ~= 1 or (p.heard or 0) ~= 1 then return nil, "hits" end
    local hit = p.hits[1]
    if hit.sourceSeal then
        if hit.sourceSeal ~= seal then return nil, "other seal" end
        return seal
    end
    if hit.seal ~= nil and hit.seal ~= (seal.chance and "C" or "R") then return nil, "other seal" end
    -- Command hits only with its proc, which its spellcast tells: without it a hit named Command's is
    -- a stored copy's, where another seal is up than the addon knows.
    if seal.chance and (p.command or 0) < 1 then return nil, "no proc" end
    if ns.registered and ns.registered.PLAYER_SWING == false then return nil, "no swing" end
    local swing = swingAt
    if not record or not swing or not AtSwing(burst) then return nil, "no swing" end
    -- A seal that hits with every swing hits only with a landed one: a known miss leaves the hit unexplained.
    -- When our own SWING_DAMAGE line already proved this swing landed, an unowned/totem miss cannot revoke it.
    local avoided = state.procAvoided
    if seal.always and (state.landed[swing] == false
        or (state.landed[swing] ~= true and avoided and avoided - swing >= -K.SAME_FRAME and avoided - swing <= K.PROC_LAG)) then
        return nil, "missed"
    end
    -- The release path already proves this later Judgement separately. The
    -- same complete result cannot erase an earlier ordinary seal proc either.
    local separateJudgement = closeJudgement
        or (burst.judgement and burst.judgement.lateBurst == burst and LaterJudgementSeparate(burst))
    if burst.atCast or burst.directRisk or ((burst.castMark or burst.judgement) and not separateJudgement) then
        return nil, "cast"
    end
    -- A cast after the hit was in, named and alone (D.OnSpellcast, closedBeforeCast), is no part of it,
    -- as long as nothing more joined the burst since.
    local closed = burst.closedBeforeCast
    local backedLate = LateSealRevoked(record)
    local settled = closed and closed.hits == burst.total and closed.lastAt == burst.lastAt
        and record and not backedLate and record.holyOrder and #record.holyOrder == closed.names
    if record and ((record.castConflict and not settled) or backedLate or record.preCastTainted or record.preCastOverflow) then
        return nil, "cast"
    end
    local cast = state.castAt
    if cast and cast >= swing - K.SAME_FRAME and cast <= burst.lastAt + K.SAME_FRAME
        and not (closeJudgement and cast == burst.judgement.at)
        and not (settled and cast > burst.lastAt) then return nil, "cast" end
    for _, pending in ipairs(state.pendingHolyCasts) do
        if pending.at <= burst.lastAt + K.SAME_FRAME and PendingHoly(pending, burst.start)
            and not HolyResolved(pending, burst.target)
            and not (closeJudgement and pending.id == 20271 and pending.at == burst.judgement.at)
            and not (settled and pending.at > burst.lastAt) then return nil, "cast" end
    end
    if burst.onlyTick or burst.tickCandidate then return nil, "ground" end
    if burst.tickTaken or burst.consRisk then
        -- In the player's own ground the one hit may be a tick. Told the active seal's by the game
        -- (NamedSeal), it keeps its card: only the burst's first hit, one behind a tick taken out
        -- would be shown before its own time was up.
        if not hit.frame or hit.frame.at ~= burst.start
            or NamedSeal(hit, ns.Now(), burst) ~= (seal.chance and "C" or "R") then return nil, "ground" end
        -- A second, independently named Righteousness hit behind the physical attack leaves the
        -- first hit with the root even on the ground. A shared frame cannot separate their names.
        if totemExtra then
            local extra = p.hits[2]
            if (burst.tickTaken and burst.extraBesideTick ~= extra)
                or extra.frame == hit.frame or NamedSeal(extra, ns.Now(), burst) ~= "R" then
                return nil, "ground"
            end
        end
    end
    return seal
end

-- A card of this burst went to the display.
local function ShowSeal(burst, p)
    burst.shown = true
    if ns.Ledger and (ns.Ledger.Taken(p) or not ns.Ledger.Claim(p)) then return end
    ns.Emit("seal", p)
end

-- Fresh casts keep the former direct-cast uncertainty window. During established
-- ground, only an early name consumed by an off-target line adds this veto.
-- Ticks use their existing CD-to-hit allowance, not a direct spell's NAME_WAIT.
-- A nearer off-target tick remains ambiguous: opaque misses cannot prove that
-- all copies and the active seal landed, even when an outcome sum would fit.
local function GroundNameConflict(burst, p)
    local fresh = burst.freshGround
    local established = burst.consRisk and p.count > 1
    if burst.consIdentified or not (fresh or established) then return nil end
    local conflict
    for _, frame in ipairs(state.nameFrames) do
        local earlyOffTarget = frame.at <= burst.start and frame.lines > 0 and frame.hits == 0
        if frame ~= burst.removedTickFrame
            and frame.at >= burst.start - K.NAME_WAIT and frame.at < ns.Now()
            and frame.unbacked and not IndependentHolyFrame(frame, "J")
            and (fresh or earlyOffTarget) then
            for _, name in ipairs(frame.names) do
                if name ~= "C" and name ~= "R" and name ~= frame.resolvedProjectile
                    and (fresh or name ~= "T" or burst.start - frame.at <= K.CONS_TICK) then
                    if name ~= "T" then return "other" end
                    conflict = "tick"
                end
            end
        end
    end
    return conflict
end

local function FreshGroundNamed(p, burst)
    if burst and not burst.release and #p.hits == 1 and state.consPreciseAt ~= nil
        and NamedSeal(p.hits[1], ns.Now(), burst) ~= nil then
        return true
    end
    for _, hit in ipairs(p.hits) do
        local f = hit.frame
        if not (SealOnlyFrame(f) and hit.order <= f.covered and not f.unbacked) then return false end
        for name, entry in pairs(f.waiting or {}) do
            if not f.has[name] or entry.missed then return false end
        end
    end
    return true
end

-- Under the existing one-tick delivery allowance, remove one possible tick
-- and the active seal's own hit from the count of observed amounts. The
-- remaining lower bound must still meet the user's release filter. This is
-- not an exact copy count and never becomes a displayed number or sound.
local function GroundReleaseAmounts(burst, p, release, record)
    if not record or record.extra or not release or release.uncertain
        or release.record ~= record or release.target ~= burst.target
        or not release.seal.chance or not release.by.always or not burst.typed
        or not (release.landed or (release.by.echo and record.echo == release.by.echo))
        or p.sourceSeal ~= release.seal or p.activeSeal ~= release.by
        or p.lone or burst.extraFrom or burst.totemExtra or burst.judgement or p.lines
        or p.heard ~= #p.hits or #p.hits - 2 < (ns.db.minProcs or 1) then return false end
    local ticks = 0
    for _, f in ipairs(state.nameFrames) do
        if f.at >= burst.start - K.NAME_WAIT and f.at < ns.Now() then
            if f.has.T and f.at >= burst.start - K.CONS_TICK then ticks = ticks + 1 end
            if f.unbacked and not IndependentHolyFrame(f, "J") then
                for _, name in ipairs(f.names) do
                    if name ~= "C" and name ~= "R" and name ~= "T" then return false end
                end
            end
        end
    end
    if ticks ~= 1 then return false end
    local frame = p.hits[1] and p.hits[1].frame
    if not frame or not frame.has.C or not frame.has.R or frame.unbacked
        or frame.sealRecord ~= record or not frame.bothSeals then return false end
    for _, name in ipairs(frame.names) do if name ~= "C" and name ~= "R" then return false end end
    for name in pairs(frame.waiting or {}) do
        if name ~= "C" and name ~= "R" and name ~= "T" then return false end
    end
    for _, hit in ipairs(p.hits) do
        if hit.frame ~= frame or hit.order > frame.covered
            or hit.order > frame.sealNamedHits then return false end
    end
    return true
end

-- A later wound on this same, still-living target separates it from the neighbour
-- that died. The usual split still has to agree with every individually named
-- amount: a Command-only frame cannot supply a Righteousness companion.
local function LivingCommandSplit(burst, p, record, killAt)
    if not p.renderHits or not record then return false end
    -- The final observation still sees this target alive. A single, positively
    -- named active-seal hit already establishes the whole 0/N damage split.
    if p.command == 0 and p.restN == 1 and #p.hits == 1
        and NamedSeal(p.hits[1], ns.Now(), burst) == "R" then return true end
    local frame = p.hits[#p.hits].frame
    if record.survivedKillAt ~= killAt and not
        (frame and frame.at == killAt and frame.sealsBeforeKill and SealOnlyFrame(frame)) then return false end
    for i, hit in ipairs(p.renderHits) do
        local family = NamedSeal(hit, ns.Now(), burst)
        if family and family ~= (i <= p.command and "C" or "R") then return false end
    end
    return true
end

-- Two seal names and a ground tick can describe three opaque hits, or two
-- hits and a miss. The tick callback may already be waiting in either case.
-- A separately identified ground hit was already excluded at ingestion.
local function MixedGroundHits(burst, p)
    if not burst.typed or not burst.consRisk or not burst.release then return false end
    local frame, retained, unnamed
    for i = 1, p.heard do
        local hit = p.hits[i]
        if not hit then break end
        local f = hit.frame
        -- A tick-only frame still present in the release has competing
        -- evidence (for example a seal name already waiting at the hit).
        if burst.inOwnGround and p.heard >= 2 and f and f.has.T and #f.names == 1
            and f.waiting and not hit.seal and not (f.hitNames and f.hitNames.T) then return true end
        local tick = f and f.waiting and f.waiting.T
        if f and (f.has.C or f.has.R) and (f.has.T or (tick and f.at - tick.at <= K.CONS_TICK))
            and not (f.hitNames and f.hitNames.T) then
            if f ~= frame then frame, retained, unnamed = f, 0, false end
            retained = retained + 1
            unnamed = unnamed or not hit.seal
            -- A cadence on its own does not place the player's ground at the
            -- swing. Keep its regular card unless a miss also contests the split.
            if unnamed and retained >= 2 and ((p.heard >= 3 and burst.inOwnGround) or f.missed) then return true end
        end
    end
    return false
end

-- Confirmed single Seal of Command proc for Retribution builds without Unsealed Wrath (e.g. 21/0/30 Holy Shock Ret):
-- requires talent proven absent (false, never unknown nil), AllSealsOn, and a proc seal (chance == true, so Prot's
-- Seal of Righteousness / Fury stays completely quiet). Never simulates copies or Unsealed Wrath releases.
local function NonWrathCommandProc(burst, seal)
    return ns.unsealedWrath == false
        and ns.AllSealsOn ~= nil and ns.AllSealsOn() == true
        and type(seal) == "table" and seal.chance == true
        and not burst.release
end

-- Command's hit, Holy Strike cast, Holy Strike's
-- hit, then both names. A cast preceding both hits cannot separate them.
-- No release, no competing spell, no ground effects and no target loss.
local function CommandBeforeStrike(burst, p, record)
    local cast = burst.afterCommand
    if not cast or not p.lone or p.command ~= 1 or not p.activeSeal or not p.activeSeal.chance
        or burst.release or burst.judgement or burst.extraFrom or burst.tickTaken
        or burst.inOwnGround or burst.consRisk or burst.tickCandidate or burst.beforeSwing
        or burst.total ~= 2 or #p.hits ~= 2 or burst.target ~= state.target or burst.targetLost
        or burst.ownKill or not record or record ~= state.swingRecord or record.firstBurst ~= burst
        or not record.copyLanded or record.echo ~= p.activeSeal.echo or record.extra or record.totemCd
        or record.targetDead or record.ownKill or record.missCoverageLost or not ns.spellMissLines
        or record.lateTargetFrames or record.lateCasts or record.preCasts then return false end
    local frame = cast.frame
    if not frame or frame ~= p.hits[1].frame or frame ~= p.hits[2].frame or frame.at ~= burst.proc
        or frame.changedTarget or frame.missed or frame.waiting or frame.unbacked
        or frame.hits ~= 2 or frame.lines ~= 2 or frame.covered ~= 2 or frame.sealNamedHits ~= 2
        or #frame.names ~= 2 or frame.names[1] ~= "C" or frame.names[2] ~= cast.name
        or p.hits[1].seal or p.hits[2].seal then return false end
    for _, other in ipairs(state.pendingHolyCasts) do
        if other ~= cast and not HolyResolved(other, burst.target) then return false end
    end
    return true
end

local function PublishCard(burst)
    local p, release, record = burst.payload, burst.release, burst.record
    if not p or burst.published then return end
    local nonWrathSingle = NonWrathCommandProc(burst, p.activeSeal or burst.seal)
    if ns.unsealedWrath ~= true and not nonWrathSingle then return end
    -- All seal procs (AllSeals.lua): a setting, asked at every card so that a switch works at once.
    local allSeals = ns.AllSealsOn ~= nil and ns.AllSealsOn() == true
    if ns.LogStatus then
        if ns.LogStatus(p.logProof) ~= nil then return end
    elseif p.logProof and not ns.LogProofValid(p.logProof) then return end
    burst.published = true
    -- The timer belongs to the first hit, not to any provisional classification.
    -- A later Judgement can invalidate that classification without extending
    -- the deadline or leaving its earlier count/sound eligible for publication.
    if not burst.payloadValid or burst.judgementDue then return end
    -- Removing a fictitious direct cast must not admit an unnamed ground
    -- hit, especially the old ground's last tick just after a recast. In the
    -- cast's former uncertainty window every retained hit needs a trailing
    -- seal-only frame. Mixed seal families still use the normal split checks.
    local beforeGround = burst.beforeFirstGround
    local settledBeforeGround = beforeGround and beforeGround.hits == burst.total
        and beforeGround.lastAt == burst.lastAt and record and record.holyOrder
        and beforeGround.names == #record.holyOrder and p.command == beforeGround.command
        and p.sourceSeal == beforeGround.source and p.activeSeal == beforeGround.active
    -- Outside fresh ground, defer the conflict until after the existing kill fallback.
    local groundCopyConflict = GroundNameConflict(burst, p)
    if burst.freshGround and groundCopyConflict then SealTrace("SEALHOLD", "fresh ground name"); return end
    if burst.freshGround and not burst.consIdentified and not settledBeforeGround
        and not FreshGroundNamed(p, burst) then SealTrace("SEALHOLD", "fresh ground unnamed"); return end
    if not burst.consIdentified and (burst.reactiveRisk or (burst.typed
        and ns.ReactiveHolyRisk and ns.ReactiveHolyRisk())) then
        SealTrace("SEALHOLD", "reactive holy", burst.reactiveWhy or (ns.ReactiveHolyWhy and ns.ReactiveHolyWhy()) or "?")
        return
    end
    if burst.typed and record and not burst.consIdentified then
        if record.preCastTainted or record.preCastOverflow then SealTrace("SEALHOLD", "holy cast"); return end
        for _, cast in ipairs(record.preCasts or {}) do
            if not HolyResolved(cast, burst.target) then SealTrace("SEALHOLD", "holy cast"); return end
        end
    end
    -- A competing cast can split an unfinished batch across frames. Its old
    -- timer must not publish the first half as 0/3, nor merge the new spell
    -- into Command. Keep this fact on the swing, beyond state.burst changes.
    local beforeStrike = allSeals and burst.afterCommand and CommandBeforeStrike(burst, p, record)
    local castUnresolved
    if burst.typed and record and record.castConflict and not burst.consIdentified and not beforeStrike then
        local closed = burst.closedBeforeCast
        local order = record.holyOrder
        if not closed or not order or #order ~= closed.names or burst.total ~= closed.hits
            or burst.lastAt ~= closed.lastAt then castUnresolved = true end
    end
    if LateSealRevoked(record) then castUnresolved = true end
    if burst.judgement and burst.judgement.lateBurst and not LaterJudgementSeparate(burst) then
        SealTrace("SEALHOLD", "late judgement")
        return
    end
    -- Consecration no longer holds a card back: its ticks matched to their CD are
    -- left out of the burst; only a burst that was nothing but a tick stays silent.
    if burst.onlyTick or burst.total < 1 then
        SealTrace("SEALHOLD", burst.onlyTick and "only tick" or "consecration tick", p.count, p.eventAt)
        return
    end
    -- A known direct Holy cast before a hit in this swing's frame competes
    -- for its identity even when the total happens to fit the copy cap.
    -- The fact belongs to the burst; a later swing/cast cannot erase it.
    local castOverlap = burst.directRisk and not burst.judgementResolved and not burst.consIdentified and not beforeStrike
    -- The totem callback can arrive after its seal hit. A single hit behind the
    -- closed group is accounted for when the confirmed extra landed at that position.
    local lateTotem = burst.totemExtra and burst.extraMax == 1 and burst.countConflict == burst.extraFrom
        and burst.extraFrom and burst.extraFrom > 0 and burst.total == burst.extraFrom + 1
    if burst.sourceConflict or (burst.countConflict and not lateTotem) or castOverlap then
        SealTrace("SEALHOLD", "ambiguous direct hits", p.count, p.eventAt)
        return
    end
    -- A prior release still owns these copies. This is a publication veto,
    -- not just a reason to skip the explicit uncounted classifier.
    -- All seal procs: such hits are no copies; they may still be the active seal's own (SingleSeal).
    local claimed
    if not release and burst.priorSources then
        if p.sourceSeal and burst.priorSources[p.sourceSeal] then claimed = true end
        for _, hit in ipairs(p.hits) do
            if hit.sourceSeal and burst.priorSources[hit.sourceSeal] then claimed = "conflict" end
        end
        if claimed == "conflict" or (claimed and not allSeals) then
            SealTrace("SEALHOLD", claimed == "conflict" and "seal conflict" or "already claimed")
            return
        end
    end
    -- Every hit named by its spell, but not as stored copies: no release. All seal procs: one hit of
    -- the active seal, named so, may still be its own card (SingleSeal); nothing else.
    local notCopies = IdentifyUncounted(burst, p) == false
    if notCopies and not allSeals then SealTrace("SEALHOLD", "uncounted copies"); return end
    if p.sourceSeal or p.activeSeal then
        for _, hit in ipairs(p.hits) do
            -- A broader R-family label cannot override a concrete Fury,
            -- Martyrdom or Righteousness identity, even on a killing group.
            if hit.sourceSeal and hit.sourceSeal ~= p.sourceSeal and hit.sourceSeal ~= p.activeSeal then
                SealTrace("SEALHOLD", "seal conflict")
                return
            end
        end
    end
    -- Windfury Totem's extra attack brings one seal hit (TotemPosition). More than one hit behind where it
    -- landed: the extra hit cannot be picked out of the rest, and Heard would leave only
    -- the last out and count the extra attack's as a stored copy. No card then.
    if burst.totemExtra and burst.extraFrom and burst.total - burst.extraFrom > 1 then
        SealTrace("SEALHOLD", "extra proc")
        return
    end
    local splitKnown = AssignSealHits(burst, p)
    if not p.exactSplit and burst.commandRisks then
        for _, risk in ipairs(burst.commandRisks) do
            -- An independently followed extra proc may account for its own
            -- post-callback hit. Without that hit the callback can still name
            -- a Command amount already inside the root group.
            local completeRoot = release and release.seal.always and release.by.chance
                and p.heard == K.STACK_MAX + 1 and p.own == 1 and not burst.extraFrom
                and risk.record == record and not risk.extra
            local separate = burst.proc and burst.proc ~= risk.at and SeparateExtraCommand(burst, risk)
            local totemProc = burst.totemCommand == risk.at
                and risk.record == record and not risk.extra
            if not completeRoot and not separate and not totemProc then SealTrace("SEALHOLD", "extra proc"); return end
        end
    end
    local copies = p.plain and p.inputCount - p.own or (p.command or 0)
    -- A callback already attached to the root may actually precede the extra
    -- swing. Unless identity or the complete copy set distinguishes it, that
    -- callback cannot turn a stored R amount into Command's own hit.
    if not p.exactSplit and p.plain and p.own > 0 and (not release or copies < release.n) then
        if release and record and record.extra and release.record ~= record and burst.proc then
            SealTrace("SEALHOLD", "extra proc")
            return
        end
        for _, risk in ipairs(burst.procContested or {}) do
            -- A separately followed second callback proves that the extra
            -- owns its own proc, leaving the earlier root callback intact.
            if not SeparateExtraCommand(burst, risk, true) then SealTrace("SEALHOLD", "extra proc"); return end
        end
    end
    if (p.command or 0)>K.STACK_MAX or (burst.typed and release
        and (copies>K.STACK_MAX or (not release.uncertain and copies>release.n))) then
        SealTrace("SEALHOLD", "copy bound", p.count, p.eventAt)
        return
    end
    -- Solo, a known copy count and an absent aura identify no target hit:
    -- an ungrouped player can damage the selected target in the same frame.
    if not burst.sure or burst.unowned then
        SealTrace("SEALHOLD", "unowned results", p.count, p.eventAt)
        return
    end
    if record and record.lateRecast then SealTrace("SEALHOLD", "late recast"); return end
    if MixedGroundHits(burst, p) then
        SealTrace("SEALHOLD", "ground copy name")
        -- Gandling: the extra attack's seal can still have its own clean
        -- later frame. ExtraSealCard checks its position, target and name.
        return burst.totemExtra and not castUnresolved and not groundCopyConflict
            and not burst.ownKill and record and not record.ownKill and not record.targetDead
    end
    local alive = ObserveTargetDeath(record) == false
    local uncertain = release and release.uncertain and release.seal.chance and (p.command or 0) < K.STACK_MAX
    -- A kill color need not concern this target and does not end observation.
    -- Neither that color nor a simultaneous target change proves its death.
    local lost = burst.targetLost or burst.target ~= state.target
        or (record and (record.lostAt or record.targetDead))
    local killAt = burst.ownKillAt or (record and record.ownKillAt)
    local killed = record and record.targetDead
    local aliveSnap = burst.aliveAfterClose
    local separateLateJ = burst.judgement and burst.judgement.lateBurst == burst and LaterJudgementSeparate(burst)
    local namesMatch = aliveSnap ~= nil and record ~= nil and record.holyOrder ~= nil and (
        #record.holyOrder == aliveSnap.names
        or (separateLateJ and #record.holyOrder == aliveSnap.names + 1
            and record.holyOrder[#record.holyOrder] == "J")
    )
    local sameSwing = state.swingRecord == record
        or (burst.settledOnKill == true and killed == true and burst.target ~= state.target)
    local survivedHits = namesMatch
        and sameSwing and not burst.extraFrom and not LateSealRevoked(record)
        and LateHitsCovered(record)
        and burst.total == aliveSnap.hits and burst.lastAt == aliveSnap.lastAt
        and (Consecration.ClosedHitsMatch(burst, record)
            or (aliveSnap.onlyR and p.command == 0 and burst.total == 1)
            or (aliveSnap.onlyC and burst.total == 1 and burst.proc and not release and p.lone and p.command == 1)
            or (aliveSnap.plainR and release and release.seal.always and release.by.chance
                and burst.total == release.n and p.plain and (p.own or 0) == 0))
        and not castUnresolved and splitKnown
        and (not (burst.targetLost or burst.target ~= state.target or record.lostAt) or killed == true)
    -- Identifying every observed hit does not prove that all copies were
    -- observed. After target loss, a missing copy may still hit the old unit.
    -- Only a target-bound kill can justify a partial group here; a complete
    -- copy set and an uninterrupted observation retain their normal split.
    local possibleKill = not alive and (burst.ownKill or (record and record.ownKill))
    -- A single active-seal hit (not a release of stored copies) has no copies to divide
    -- once the server's own Echo proved this swing stored activeSeal rather than releasing
    -- another family. Keep only the single positively named amount from a clean 1-line/1-hit frame.
    local hit = p.hits[1]
    local activeFamily = p.activeSeal and (p.activeSeal.chance and "C" or (p.activeSeal.always and "R" or nil))
    local trailingNamed = hit and activeFamily and NamedSeal(hit, ns.Now(), burst, false) == activeFamily
    local earlyNamed = killAt and killAt == burst.lastAt and hit and activeFamily == "C"
        and hit.frame and hit.frame.lines == 1 and NamedSeal(hit, ns.Now(), burst, true) == "C"
    local singleActive = (lost or possibleKill) and allSeals and not release and burst.typed
        and burst.total == 1 and not burst.extraFrom and record and not record.killingSwing
        and p.activeSeal and activeFamily
        and (nonWrathSingle or (record.counted and record.echo == p.activeSeal.echo))
        and (not p.activeSeal.chance or (p.lone and p.command == 1 and burst.proc))
        and (not p.activeSeal.always or (p.command == 0 and not burst.proc))
        and ns.spellMissLines and not record.missCoverageLost
        and not burst.tickTaken and not burst.tickCandidate
        and hit and hit.frame and hit.frame.hits == 1
        and (trailingNamed or earlyNamed)
    local requiredCopies = release and not release.uncertain and release.n or K.STACK_MAX
    local ambiguous
    -- The target may remain selected after dying. An unbound marker with no
    -- readable living-target state still leaves a truncated opaque split
    -- ambiguous; it does not invalidate individually identified hits.
    -- If the target was observed alive past BURST_GAP after the named seal
    -- group closed (e.g. killed later by Holy Strike inside the 400 ms window),
    -- the release itself did not kill it and keeps its normal split.
    if (lost or possibleKill) and not survivedHits and not singleActive then
        ambiguous = not p.exactSplit and (p.generic or (not release and (p.plain or (p.command or 0) > 0)))
        if release then
            local both = (release.seal.chance and release.by.always)
                or (release.seal.always and release.by.chance and ((p.command or 0) > 0 or burst.proc))
            -- An untyped target miss beside Command's proc identifies no
            -- spell. It cannot certify that every killing hit was Righteousness.
            ambiguous = both and p.count <= release.n and not p.exactSplit
        end
    end
    p.away = burst.target ~= state.target or burst.away or nil
    -- A kill line can precede the last hit while the unit still looks alive.
    -- The incomplete Command release at Malicious Spirit had two Command hits.
    -- Its active seal's Echo proves the switch, not a Righteousness damage amount.
    -- A trailing Command-only frame lets the release keep the original amounts
    -- without claiming a copy count, a second seal's hit or a target-bound kill.
    local killSplit = killAt and killAt == burst.lastAt and release and release.seal.chance and release.by.always
        and not p.exactSplit and p.heard > 0 and p.heard <= release.n
        and not (alive and not lost and LivingCommandSplit(burst, p, record, killAt))
    local commandAmounts = killSplit and release.record == record and release.landed and not release.uncertain
        and burst.typed and not burst.consRisk and not groundCopyConflict and not castUnresolved
        and not burst.extraFrom and not p.lines and p.heard == #p.hits and p.heard - 1 >= (ns.db.minProcs or 1)
    if commandAmounts then
        for _, amountHit in ipairs(p.hits) do
            if NamedSeal(amountHit, ns.Now(), burst) ~= "C" then commandAmounts = false; break end
        end
    end
    -- Losing the target can hide later copies. It does not undo an independently
    -- named active-seal amount already received on the old target before the switch.
    if lost and copies < requiredCopies and not killed and not survivedHits and not singleActive and not commandAmounts then
        SealTrace("SEALHOLD", "incomplete observation", p.count, p.eventAt)
        return
    end
    if ambiguous or uncertain or killSplit then
        -- The kill fallback relaxes the split, never source/spell ownership.
        -- Keep every guard above it. No inferred/missing line amount, extra
        -- attack or unrelated target loss may become a seal kill card.
        -- A matching GUID death or a readable death state of the still-bound
        -- target is direct evidence. A kill color alone names no target.
        -- A killing group received wholly before the first competing cast can
        -- still show its proven amounts, without assigning copies or sound.
        -- Any additional hit revokes this snapshot. It never certifies a
        -- normal split, and needs the same-frame own kill and target loss.
        local beforeCast = burst.beforeConflictingCast
        local preCastKill = beforeCast and beforeCast.hits == burst.total
            and beforeCast.lastAt == burst.lastAt and killAt == burst.lastAt and burst.droppedAt == killAt
        -- An extra announced only after every root hit cannot contaminate
        -- those earlier amounts. Hits appended after it remain ineligible.
        local beforeExtra = not burst.extraFrom or burst.extraFrom >= burst.total
        if (killed or commandAmounts) and release and burst.typed and beforeExtra and not p.lines
            and #p.hits > 0 and p.heard == #p.hits and (not castUnresolved or preCastKill) then
            -- One positively named hit can be the active seal's killing blow.
            -- Keep its identity even when the number of released copies is unknown.
            if killed and #p.hits == 1 then
                local family = NamedSeal(p.hits[1], ns.Now(), burst)
                if (family == "R" and release.seal.chance and release.by.always)
                    or (family == "C" and release.seal.always and release.by.chance) then
                    p.amountSeal = release.by
                end
            end
            p.kill, p.uncounted, p.silent = killed or nil, not killed or nil, true
            p.command, p.stacks, p.rest, p.restN, p.own = nil, nil, nil, nil, nil
            p.plain, p.generic, p.whiff, p.lone = false, false, false, false
            p.restFirst, p.ownFirst, p.name = nil, nil, nil
            p.renderHits = nil
            p.unsealed = allSeals or nil -- all seal procs: a release's card carries Unsealed Wrath's icon
            ShowSeal(burst, p)
        else
            SealTrace("SEALHOLD", uncertain and "unknown stack" or "kill split", p.count, p.eventAt)
        end
        return
    end
    -- Both seal names and more own damage lines than target results: the
    -- unseen line could be a landed copy. Do not label that release 0/N.
    if p.whiff and not p.exactSplit and #p.hits == 1 then
        local f = p.hits[1].frame
        -- A target switch can split the two seals across enemies even when
        -- both names arrived a frame before the damage lines.
        local waiting = f and f.waiting
        local ahead = waiting and waiting.C and waiting.R and not waiting.C.missed and not waiting.R.missed
        if f and ((f.bothSeals and f.unbacked) or ahead) and f.lines > f.hits and not f.missed then
            SealTrace("SEALHOLD", "incomplete observation", p.count, p.eventAt)
            return
        end
    end
    if castUnresolved then SealTrace("SEALHOLD", "holy cast"); return end
    if not splitKnown then SealTrace("SEALHOLD", "split unknown"); return end
    -- Outside the fresh cast window, preserve the accepted silent kill
    -- fallback above. An unresolved early ground name must not become a
    -- copy count or sound on an ordinary release.
    if groundCopyConflict then
        -- A proved release still owns these target amounts. An unresolved tick
        -- can spoil the split, not invent a release or justify a copy sound.
        -- Keep the accepted amount-only presentation; never label it a kill.
        if groundCopyConflict == "tick" and not nonWrathSingle and not claimed and not notCopies
            and not lost and not possibleKill and not killed
            and GroundReleaseAmounts(burst, p, release, record) then
            p.uncounted, p.silent = true, true
            p.command, p.stacks, p.rest, p.restN, p.own = nil, nil, nil, nil, nil
            p.plain, p.generic, p.whiff, p.lone = false, false, false, false
            p.restFirst, p.ownFirst, p.name, p.renderHits = nil, nil, nil, nil
            p.unsealed = allSeals or nil
            ShowSeal(burst, p)
        else SealTrace("SEALHOLD", "ground copy name") end
        return
    end
    -- All seal procs (AllSeals.lua): every seal hit gets a card, not only
    -- releases of stored copies. Releases keep their card and are marked with Unsealed Wrath's icon,
    -- copies of no counted seal too ("×3", generic, as before). A hit that set off no copies gets
    -- its seal's card only where it surely is that seal's (SingleSeal); else none, as before.
    if allSeals then
        local isRelease = not nonWrathSingle and not claimed and not notCopies and not p.lone and ((p.plain and p.heard > p.own)
            or (not p.plain and not p.generic and ((p.command or 0) > 0 or p.whiff))
            or (p.generic and p.count >= 2))
        p.unsealed = isRelease or nil
        if not isRelease then
            local seal, why = SingleSeal(burst, p, record, beforeStrike)
            if not seal then SealTrace("SEALHOLD", notCopies and "uncounted copies" or "single", why); return end
            p.single, p.count, p.heard = true, 1, 1
            if p.lone then
                -- Command's own proc while it is up: its card, without a count.
                ShowSeal(burst, p)
                return
            end
            -- The active seal's own hit: its name over the amount, as a release of copies.
            p.plain, p.lone, p.generic, p.whiff = true, false, false, false
            p.own, p.rest, p.restN, p.command, p.stacks, p.renderHits = 0, nil, 0, 0, nil, nil
            p.name, p.icon = seal.name, seal.icon or p.icon
            ShowSeal(burst, p)
            return
        end
    end
    -- A target that was left has had this card already, with its sound (SealLedger.lua, Gone).
    if ns.Ledger and ns.Ledger.Taken(p) then burst.shown = true; return end
    if p.lone then SealTrace("SEALHOLD", "lone hit"); return end
    if p.plain then
        if p.heard > p.own then ShowSeal(burst, p) else SealTrace("SEALHOLD", "own hit only") end
        return
    end
    ns.QueueSound("seal", p)
    if p.generic then
        if p.count >= 2 and burst.showGeneric then ShowSeal(burst, p)
        else SealTrace("SEALHOLD", "unknown seal") end
    elseif p.whiff then
        if ns.db.whiff then ShowSeal(burst, p) else SealTrace("SEALHOLD", "whiff off") end
    elseif p.command >= (ns.db.minProcs or 1) then
        ShowSeal(burst, p)
    else
        SealTrace("SEALHOLD", "below minimum")
    end
end

-- Every seal hit gets a card. The seal hit of Windfury Totem's extra attack is
-- left off the swing's own card (TotemPosition, Heard): where that card is shown, the hit gets one of its
-- own, the active seal's name over its amount, no count, no sound and no Unsealed Wrath symbol. Only
-- with all seal procs shown, the target still there, and an individually confirmed hit of the
-- active seal. Command additionally needs its own proc after the physical attack.
local function ExtraSealCard(burst)
    local p = burst.payload
    if not (ns.AllSealsOn ~= nil and ns.AllSealsOn() == true) then return end
    if not burst.totemExtra or burst.extraMax ~= 1 or burst.judgement or burst.lines or p.lines or p.kill or p.uncounted then return end
    local seal, hits = p.activeSeal, burst.hits
    if type(seal) ~= "table" or not (seal.always or burst.totemCommand) then return end
    if burst.target ~= state.target or burst.targetLost then return end
    -- Exactly one hit behind where the attack landed: a second hit there is
    -- another spell's (a tick), and which is the seal's is not told. Ground
    -- elsewhere does not veto a separately named hit, just as for SingleSeal.
    if burst.total < 2 or #hits ~= burst.total or burst.total ~= burst.extraFrom + 1 then return end
    local hit = hits[#hits]
    if burst.tickCandidate or (burst.tickTaken and burst.extraBesideTick ~= hit) then return end
    if NamedSeal(hit, ns.Now(), burst) ~= (burst.totemCommand and "C" or "R") then return end
    if ns.Ledger and not ns.Ledger.Claim({ hits = { hit } }) then return end
    ns.Emit("seal", { hits = { hit }, eventAt = p.eventAt, soundAt = p.soundAt, anchor = p.anchor, logProof = p.logProof,
        single = true, plain = not burst.totemCommand, lone = false, generic = false, whiff = false, silent = true,
        count = 1, heard = 1, inputCount = 1, own = 0, restN = 0, command = burst.totemCommand and 1 or 0,
        name = seal.name, icon = seal.icon, crit = hit.crit, activeSeal = seal, extraAttack = true })
end

local function Publish(burst)
    if burst.published then return end
    if ns.Ledger then ns.Ledger.First() end
    local extraOnly = PublishCard(burst)
    if burst.published and (burst.shown or extraOnly) then ExtraSealCard(burst) end
end

-- The position belongs to one burst of this swing. Zero means the physical attack arrived
-- before its first Holy hit. Keep the evidence provisional until the card's fixed deadline.
local function TotemPosition(burst)
    local r = burst.record
    if not r or not r.totemCd or r.totemMiss or burst.start - r.at > K.HIT_LAG_SURE then return end
    -- A physical hit and a Command cast with one client timestamp have no reliable order.
    if r.totemCommandAt and r.totemProcAt == r.totemCommandAt then return nil, true end
    if r.totemCommandAt and (not r.totemProcAt or r.totemProcAt < r.totemCommandAt) then return end
    if r.totemAmbiguous or (r.totemKind == "free" and r.totemCast) then return nil, true end
    if r.totemBurst ~= burst or r.totemStart ~= burst.start then return end
    -- A provisional tick can leave the Holy list before the deadline. Its former index cannot
    -- identify the boundary in the shortened list.
    if r.totemFrom > 0 and (not r.totemPriorHit or burst.hits[r.totemFrom] ~= r.totemPriorHit) then return nil, true end
    if r.totemCommandAt then
        -- The physical hit alone does not proc Command. In a UBRS recording three named
        -- Righteousness copies preceded it, and Command was cast and hit later.
        local from, release = r.totemFrom, burst.release
        if not (release and release.seal.always and not release.uncertain
            and from == release.n and from > 0) then return nil, true end
        local frame = burst.hits[1].frame
        if not frame or frame.sealRecord ~= r or frame.hits ~= from or frame.sealNamedHits ~= from
            or frame.missed or #frame.names ~= 1 or not frame.has.R or frame.waiting
            or burst.hits[from].frame ~= frame or frame.at > r.totemCommandAt then return nil, true end
        return from, false, r.totemProcAt
    end
    return r.totemFrom
end

-- In a recording both stored Righteousness copies are
-- covered by their cooldown in the swing frame. Consecration's name comes
-- early there, and its result arrives on the established target's next beat.
function Consecration.LaterSharedTick(burst, frame, candidate)
    local release, record = burst.release, burst.record
    local prior = candidate.priorTargetAt
    local index = #burst.hits
    if not prior or candidate.at - prior >= 1 - K.TICK_SLACK or not release or release.uncertain
        or not release.seal.always or not release.by.chance or burst.proc or burst.extraFrom or burst.judgement
        or not record or release.record ~= record or record.extra or record.totemCd or record.castConflict
        or not record.holyOrder or #record.holyOrder ~= 1 or record.holyOrder[1] ~= "R"
        or frame.sealRecord ~= record or frame.firstSeal ~= "R" or not frame.has.R or #frame.names ~= 2
        or frame.lines ~= frame.hits or frame.missed or frame.waiting or frame.hits ~= release.n
        or candidate.index ~= frame.hits or burst.total ~= index or index ~= frame.hits + 1 then return end
    local hit = burst.hits[index]
    local late = hit.frame
    if late and late.at - candidate.at > K.BURST_GAP and late.at - candidate.at <= K.CONS_TICK
        and math.abs(late.at - prior - 1) <= K.TICK_SLACK and late.hits == 1 and late.lines == 1
        and #late.names == 0 and not late.waiting and not late.missed and not hit.seal then return index end
end

-- Updates the tentative payload. Only Publish hands it to Display, at the fixed deadline.
local function Present(burst, settled)
    if burst.published then return end
    if not burst.sealContext then
        local record = burst.record
        if record then
            burst.seal = record.activeSeal or record.seal
            burst.sealBefore, burst.sealAt = record.sealBefore, record.sealAt
            -- The same historical seal owns both this hit and its inventory.
            -- A later cast/Echo cannot consume copies behind an unchanged card.
            record.hitContext = true
        else
            burst.seal, burst.sealBefore, burst.sealAt = state.seal, state.sealBefore, state.sealAt
        end
        burst.sealContext = true
        -- Eligibility, like the seal roles, belongs to the first own hit.
        -- Recounting after a later cast may create a release for future hits,
        -- but cannot turn an already observed active proc into stored copies.
        burst.releaseCandidate = state.release
    end
    -- Unknown capability cannot publish, but must still preserve hit history:
    -- a later Echo establishes capability, not a different seal for this hit.
    if ns.unsealedWrath ~= true and not NonWrathCommandProc(burst, burst.seal) then
        -- Once per burst: what the check counts is cards held, not hits.
        if not burst.wrathHeld then burst.wrathHeld = true; SealTrace("SEALHOLD", "wrath unknown") end
        return
    end
    burst.payloadValid = false
    local payload = burst.payload
    if not payload then
        -- Start the deadline even while the assignment is invalid. A later
        -- resolution may use this timer, never start a fresh hit window.
        local due = burst.start + (burst.sure and K.HIT_LAG_SURE or K.HIT_LAG)
        -- Pre-size hash part in Lua 5.1 constructor (nil fields count toward nhash) to avoid 3x rehash in Classify.
        payload = { hits = burst.hits, eventAt = burst.start, soundAt = due, anchor = burst.anchor,
            logProof = ns.CaptureLogProof and ns.CaptureLogProof(),
            sourceSeal = nil, activeSeal = nil, count = nil, crit = nil, lines = nil, away = nil,
            heard = nil, stacks = nil, lone = nil, plain = nil, generic = nil, whiff = nil,
            rest = nil, own = nil, restN = nil, restFirst = nil, ownFirst = nil, inputCount = nil,
            exactSplit = nil, renderHits = nil, name = nil }
        burst.payload = payload
        local owner, epoch = state, state.sealEpoch
        local pending = state.sealPending
        pending[#pending + 1] = burst
        ns.After(math.max(0, due - ns.Now()), function()
            for i = #pending, 1, -1 do
                if pending[i] == burst then table.remove(pending, i); break end
            end
            if state == owner and state.sealEpoch == epoch then
                -- A tick CD's frame within SEAL_LAG of the swing (OnConsecrationCooldown), decided now that
                -- every CD of that frame is in: its hit was the tick unless Command's CD came in that frame
                -- (Righteousness' CD can lead its own hit by a frame).
                local candidate = burst.tickCandidate
                if candidate and not burst.tickTaken and not burst.published then
                    burst.tickCandidate = nil
                    local rec = burst.record
                    local hit = burst.hits[candidate.index]
                    local frame = hit and hit.frame
                    -- A lone target hit followed only by the tick's name has
                    -- its own frame, even a few milliseconds from Command.
                    -- Several mobs in the ground can produce multiple lines
                    -- but one target hit. Require the remaining group to be
                    -- independently closed by both seal callbacks.
                    local last = burst.hits[burst.total]
                    local seals = last and last.frame
                    local separate = candidate.index == 1 and seals and seals ~= frame
                        and seals.at > candidate.at and seals.sealRecord == rec and seals.bothSeals
                        and seals.hits == burst.total - 1 and seals.sealNamedHits == seals.hits
                        and #seals.names == 2 and not seals.unbacked and not seals.missed
                        and not seals.changedTarget and not seals.waiting
                    local tickAlone = burst.release and frame and frame.at == candidate.at and frame.has.T
                        and #frame.names == 1 and frame.hits == 1 and (frame.lines == 1
                            or (frame.lines > 1 and separate and burst.inOwnGround and not frame.changedTarget))
                        and frame.covered == 1 and not frame.waiting and not frame.missed and not hit.seal
                    local commandNear = rec and rec.commandCdLast and math.abs(rec.commandCdLast - candidate.at) <= K.SAME_FRAME
                    local shared = burst.release and burst.inOwnGround and frame and frame.has.T and frame.hits >= 2
                        and frame.sealNamedHits == frame.hits and not (frame.hitNames and frame.hitNames.T)
                    local tickIndex
                    if shared then
                        tickIndex = Consecration.LaterSharedTick(burst, frame, candidate)
                    elseif hit and burst.total >= candidate.index and (tickAlone or not commandNear) then
                        tickIndex = candidate.index
                    end
                    if tickIndex then
                        -- An isolated tick before the totem moved the boundary
                        -- one slot. If the tick itself was the boundary, the
                        -- preceding hit must still prove the copies for a later Command.
                        if tickAlone and rec and rec.totemBurst == burst and rec.totemPriorHit
                            and rec.totemFrom + 1 == #burst.hits
                            and (rec.totemFrom > tickIndex or (rec.totemFrom == tickIndex
                                and rec.totemCommandAt and tickIndex > 1))
                            and burst.hits[rec.totemFrom] == rec.totemPriorHit then
                            if rec.totemFrom == tickIndex then rec.totemPriorHit = burst.hits[tickIndex - 1] end
                            rec.totemFrom = rec.totemFrom - 1
                            burst.extraBesideTick = burst.hits[#burst.hits]
                        end
                        -- Removing an early Consecration tick reduces the recorded closed count by 1;
                        -- fail closed (nil) when <= 2 hits were closed because a closed C+R batch
                        -- requires at least two real seal hits after the tick is removed.
                        if rec and rec.firstBurst == burst and rec.sealClosedHits and tickIndex <= rec.sealClosedHits then
                            rec.sealClosedHits = rec.sealClosedHits > 2 and (rec.sealClosedHits - 1) or nil
                        end
                        if burst.totemAfterClose and tickIndex <= burst.totemAfterClose then
                            burst.totemAfterClose = burst.totemAfterClose - 1
                        end
                        local oldStart = burst.start
                        burst.tickTaken = true
                        burst.removedTickFrame = frame
                        table.remove(burst.hits, tickIndex)
                        burst.total = burst.total - 1
                        if tickIndex == 1 and burst.hits[1] and burst.hits[1].frame and burst.hits[1].frame ~= frame then
                            burst.start = burst.hits[1].frame.at
                            if rec and rec.totemBurst == burst and rec.totemStart == oldStart then
                                rec.totemStart = burst.start
                            end
                        end
                        if burst.total < 1 then burst.total, burst.onlyTick = 0, true end
                        SealTrace("TICK", "swing-frame")
                        if not burst.onlyTick then Present(burst, true) end
                    end
                end
                local from, ambiguous, command = TotemPosition(burst)
                if command and burst.total == from and state.procAvoided and state.procAvoided >= command
                    and state.procAvoided - command <= K.PROC_LAG then
                    -- The extra did not land. Keep every preceding copy.
                    burst.totemCommand = command
                    from = nil
                    Present(burst, true)
                elseif command then
                    local hit = burst.hits[from + 1]
                    if not (hit and burst.total == from + 1 and hit.frame and hit.frame.at >= command
                        and hit.frame.hits == 1 and hit.frame.lines == 1
                        and NamedSeal(hit, ns.Now(), burst) == "C") then ambiguous = true end
                end
                if ambiguous or (burst.totemAfterClose and (not from or from > burst.totemAfterClose)) then
                    burst.countConflict = true
                elseif from then
                    burst.totemExtra, burst.totemCommand = true, command
                    burst.extraFrom = math.min(from, burst.extraFrom or from)
                    burst.extraMax = math.max(burst.extraMax or 0, (burst.extraProcs or 0) + 1)
                    Present(burst, true)
                end
                Publish(burst)
            end
        end)
    end
    -- Same-frame Judgement competes for the Holy amounts. Wait for that frame's
    -- result and named order before sending any of its amounts to Display.
    if burst.judgement and not settled then
        if not burst.judgementDue then
            burst.judgementDue = true
            local owner, epoch, frame = state, state.sealEpoch, ns.Now()
            ns.After(0, function()
                burst.judgementDue = nil
                if state ~= owner or state.sealEpoch ~= epoch or (burst.dropped and burst.droppedAt ~= frame) then return end
                if burst.dropped then burst.away, burst.judgementFrame = true, frame end
                Present(burst, true)
            end)
        end
        return
    end
    local view = SeparateJudgement(burst)
    if not view then return end
    burst.judgementResolved = view ~= burst or LaterJudgementSeparate(burst) or (burst.judgement
        and (burst.judgement.avoided or burst.judgement.separate))
    if view.total == 0 then return end -- Judgement alone cannot consume a pending seal release
    Classify(view, payload)
    burst.release, burst.proc = view.release, view.proc
    payload.hits = view.hits
    IdentifyUncounted(view, payload)
    burst.showGeneric = AtSwing(burst) and not (state.seal and SealSwungBefore(burst))
    burst.payloadValid = true
end

-- A release no burst has claimed a moment after its swing. With a seal that always hits up or
-- stored, the swing did not land (a hit would have come): nothing was set off, and the copies are
-- still stored. With neither, nothing coming of it means the copies stayed silent.
local function Settle(release)
    if release.owner ~= state or release.epoch ~= state.sealEpoch or release.used
        or ns.Now() < release.at + K.WHIFF_WAIT then return end
    local stack = state.stack
    -- A matching own Echo establishes consumption even when log lines were
    -- unavailable. Otherwise Settle would restore old C3 and later invent a
    -- silent 0/3.
    if release.sure and (release.landed or (release.record and release.record.echo == release.by.echo)) then
        if not state.claimedCopies[release.seal] then state.claimedCopies[release.seal] = true; state.claimedSnap = nil end
        if release.killingSwing and state.echoWrath and not release.echo then
            -- In a recording: retained C3 and consumed C3/R1 with a missing notice
            -- have the same client evidence. Neither restoring C3 nor claiming
            -- an exact new R1 is safe. Keep the simulation explicitly uncertain.
            state.copyUnknown, state.copyUnknownSeal, state.provenSeal, state.provenCopies = true, nil, nil, 0
        end
        -- The player's own lines said it landed, so the copies were consumed on the server,
        -- though not one hit was heard. A white swing that killed the target outright leaves
        -- no living target for seals to trigger on (not even the guaranteed active seal hits;
        -- server log), so never emit a 0/N whiff card for it.
        release.used = true
        if state.release == release then state.release = nil end
        return
    end
    if release.sure then
        if state.release == release then state.release = nil end
        if stack.seal == release.by and stack.times[1] == release.at then
            stack.seal, stack.times, stack.at = release.seal, release.times, release.stackAt
        end
        return
    end
    if state.release ~= release then return end
    release.used = true
    -- No line-free whiff card: neither absence nor a solo aura scan proves a release.
end

-- Without trusted own lines, a lost target result cannot prove a landed swing. Preserve
-- the possible copies in the simulation, but claim an exact denominator only
-- when own swing lines / matching Echoes prove the same count (capped at three).
-- Keep the evidence on the times table so rollback restores it with the copies.
local function UncertainCopies(times, now)
    if not times.proof then return false end
    local proven, last = 0, nil
    for i, at in ipairs(times) do
        local proof = times.proof[i]
        if proof == true or (proof and proof.copyLanded) then
            if last and at - last > K.STACK_TIME then proven = 0 end
            proven, last = proven + 1, at
        end
    end
    if last and now - last > K.STACK_TIME then proven = 0 end
    return math.min(K.STACK_MAX, proven) < math.min(K.STACK_MAX, #times)
end

-- Audio cannot be rolled back with a missed swing. Count only own landed
-- results / matching Echoes, independently of the provisional damage model.
-- Wait until the frame ends so a same-frame seal cast can settle the owner.
local function NotifyCopies()
    if state.copyNotice then return end
    state.copyNotice = true
    local owner, epoch = state, state.sealEpoch
    ns.After(0, function()
        if state ~= owner or state.sealEpoch ~= epoch then return end
        state.copyNotice = nil
        local stack, count, last = state.stack, 0, nil
        for i, at in ipairs(stack.times) do
            local proof = stack.times.soundProof and stack.times.soundProof[i]
            local echo = proof and proof.echo and proof.activeSeal and proof.echo == proof.activeSeal.echo
            -- A killing white hit may consume the old stack without creating
            -- a new one. Its own matching Echo must prove the new copy before
            -- audio, not only when Settle later marks the inventory uncertain.
            if proof and proof.copyLanded and (not proof.killingSwing or echo) then
                if last and at - last > K.STACK_TIME then count = 0 end
                count, last = count + 1, at
            end
        end
        if last and ns.Now() - last > K.STACK_TIME then count = 0 end
        if ns.OnCopies and stack.seal and not state.copyUnknown then
            ns.OnCopies(stack.seal, math.min(K.STACK_MAX, count), stack)
        end
    end)
end

local function ConfirmCopy(at)
    local record = state.swingRecord
    if record and record.at == at then record.copyLanded = true end
    NotifyCopies()
end

local function RemoveCopy(times, index)
    table.remove(times, index)
    if times.proof then table.remove(times.proof, index) end
    if times.soundProof then table.remove(times.soundProof, index) end
end

-- An own swing: it stores a copy of the seal that is up, or, with copies of another seal stored,
-- sets those off and starts anew. Taken as landed until its result says otherwise.
local function Attack(now, observed)
    if ns.unsealedWrath ~= true then return end
    -- An extra swing stores or consumes simulated copies only with its own observed Echo. Since the
    -- 11 November hotfix many totem extras store none, but a landed one still can (server logs:
    -- an Echo dose 23-29 ms after the extra swing), so the Echo decides, never the kind of swing.
    -- Normal swings retain their fallback.
    local record = state.swingRecord
    if record and record.at == now and record.extra and not record.echo then return end
    if record then record.discharge = nil end
    local stack, seal = state.stack, observed or state.seal
    if #stack.times > 0 and now - stack.at > K.STACK_TIME then
        stack.times = {}
        if ns.OnCopies then ns.OnCopies(stack.seal, 0, stack) end
    end
    state.attackAt, state.attackStackAt = now, stack.at
    -- A seal that ran out is not up: its swing stores no copy and sets none off (server
    -- log: Command cast, one swing with it, the next 33 s after the cast with no seal; counted as a
    -- second copy, the release after it read "0/2" where one was stored). Only where the cast was seen.
    -- Within SEAL_SLACK of its end either may be true: the copy is counted, the count told as unsure
    -- (release.uncertain), so that no release shows a number that may be one off.
    local gray = false
    if not observed and seal and state.sealSure and state.sealCastAt and state.sealAt and state.sealCastAt >= state.sealAt then
        local age = now - state.sealCastAt
        if age > K.SEAL_TIME + K.SEAL_SLACK then seal = nil
        elseif age > K.SEAL_TIME - K.SEAL_SLACK then gray = true end
    end
    if not seal then return end
    if record and record.at == now then
        record.counted, record.activeSeal = true, seal
        if observed and observed == record.seal then
            record.sealBefore, record.sealAt = record.initialBefore, record.initialSealAt
        else
            record.sealBefore, record.sealAt = state.sealBefore, state.sealAt
        end
    end
    -- From here on every swing is counted: copies stored before it are all the addon cannot know.
    state.countedFrom = state.countedFrom or now
    local startsStack = #stack.times > 0 and stack.seal ~= seal
    if record then record.startedStack = startsStack end
    if startsStack then
        local release = {
            owner = state, epoch = state.sealEpoch,
            seal = stack.seal, n = math.min(K.STACK_MAX, #stack.times), at = now, by = seal, always = seal.always,
            target = state.target,
            record = state.swingRecord,
            anchor = record and record.anchor,
            uncertain = state.copyUnknown or UncertainCopies(stack.times, now) or stack.times.gray == true,
            sure = seal.always or stack.seal.always,
            times = stack.times, stackAt = stack.at,
        }
        state.release = release
        if record then record.discharge = release end   -- SealLedger.lua
        if record and record.echo and record.echo == seal.echo then
            if not state.claimedCopies[release.seal] then state.claimedCopies[release.seal] = true; state.claimedSnap = nil end
        end
        SealTrace("REL", release.n, release.seal.chance and 1 or 0)
        stack.seal, stack.times, stack.at = seal, { now }, now
        ns.After(K.WHIFF_WAIT, function() Settle(release) end)
    else
        stack.seal, stack.at = seal, now
        stack.times[#stack.times + 1] = now
        if gray then stack.times.gray = true end
        if #stack.times > K.STACK_KEPT then
            RemoveCopy(stack.times, 1)
        end
    end
    if ns.eventsReady == false or (not ns.linesOn and (ns.InGroup() or (ns.LogStatus and ns.LogStatus() ~= nil))) then
        if not stack.times.proof then
            stack.times.proof = {}
            for i=1,#stack.times do stack.times.proof[i] = true end
        end
        -- Distinct swings may have the same timestamp: an extra's one Echo
        -- cannot also prove that the root stored a copy.
        stack.times.proof[#stack.times] = record or false
    elseif stack.times.proof then
        stack.times.proof[#stack.times] = true
    end
    stack.times.soundProof = stack.times.soundProof or {}
    stack.times.soundProof[#stack.times] = record or false
    -- A class-only swing during deferred registration has no damage result.
    -- Keep it for a matching Echo. Only ConfirmCopy may notify Twist then.
    if ns.eventsReady ~= false then NotifyCopies() end
end

-- A seal cast in the very frame of a swing, after its event: the server had the new seal for that
-- swing already (seen as Righteousness cast right after the swing event, no proc of Command,
-- and a Holy hit that only Righteousness or a copy could make). The swing is counted again with
-- the new seal: what it stored or set off under the old one is taken back first. Hits that came
-- before the cast keep what they were given.
local function AttackAgain(now, observed)
    local record = state.swingRecord
    -- A seal cast after the swing's own Echo cannot change which seal that
    -- swing used, even when both events share a timestamp.
    if not observed and record and record.at == now and record.echo and record.activeSeal
        and record.echo == record.activeSeal.echo then return end
    local stack, release = state.stack, state.release
    if release and release.at == now then
        if release.used then return end
        release.used = true
        state.release = nil
        stack.seal, stack.times, stack.at = release.seal, release.times, release.stackAt
    else
        local times = stack.times
        for i = #times, 1, -1 do
            if times[i] == now then
                RemoveCopy(times, i)
                break
            end
        end
        stack.at = state.attackStackAt or stack.at
    end
    if check.active and ns.sealClass then
        RecNote(now, "AGAIN")
        if release and release.at == now and check.releases > 0 then check.releases = check.releases - 1 end
    end
    ns.Trace("AGAIN")
    Attack(now, observed)
end

-- A cast can be reported just after the swing that already used it. Only the Echo of that
-- new seal proves this for a later frame; elapsed time alone cannot tell when the cast took
-- effect. Keep the evidence on the swing object, so duplicates cannot recount it twice.
local function EchoRecount(record)
    if not (record and record.target == state.target and record.recast and not record.recounted
        and record.echo and record.echo == record.recast.echo and record.counted and state.seal == record.recast) then return end
    record.recounted = true
    if record.recastLate then record.lateRecast = true end
    AttackAgain(record.at)
    local burst = state.burst
    if burst and not burst.dropped and burst.swing == record.at and burst.owned then Present(burst) end
end

-- Swings too long ago for their result to come are no longer waited for. An extra attack's own
-- result comes later than a swing's: about 2.1 s after its swing event (AVOID_FROM, AVOID_TO
-- below; Windfury Totem), so one whose Windfury message waits for it (a shaman alone)
-- is waited for that long, as long as no later swing of the player's could own that result.
local function LateExtra(now, pending)
    local swing = pending[1]
    if not state.extra[swing] or now - swing > K.EXTRA_WAIT then return false end
    for i = 2, #pending do
        if not state.extra[pending[i]] and now - pending[i] >= K.RESULT_MIN then return false end
    end
    return true
end

local function Expire(now)
    local pending = state.pending
    while pending[1] and now - pending[1] > K.RESULT_WAIT and not LateExtra(now, pending) do
        local swing = table.remove(pending, 1)
        state.extra[swing], state.landed[swing] = nil, nil
    end
end

local ExtraResult   -- below, with Windfury's message

-- The result of a physical attack on the target: it is the oldest swing's that still waits for
-- one. A swing that did not land stored nothing.
local function Result(now, avoided, amount, crit)
    if state.castAt and now - state.castAt <= K.SAME_FRAME then return end
    if ns.sealClass and avoided and state.swingAt and now - state.swingAt <= K.PROC_LAG then
        -- With HIVE own spell-miss lines active, an unowned party member's miss/parry/dodge
        -- on the target must not cancel our own seal proc, nor may a confirmed Windfury Totem miss.
        local foreignOnly = ns.linesOn and ns.spellMissLines and ns.InGroup() and state.ownSpellMissAt ~= now
        local frame = state.nameFrame
        local totemOnly = state.totemMissAt == now and (not frame or frame.at ~= now or (frame.missCount or 0) <= 1)
        if not foreignOnly and not totemOnly then
            state.procAvoided = now
            -- After the hits of this swing's burst: what it is made of changes (ProcAvoided).
            local burst = state.burst
            if burst and burst.owned and not burst.dropped and burst.payload and burst.swing == state.swingAt
                and burst.proc and now - burst.proc <= K.PROC_LAG then
                Present(burst)
            end
        end
        return
    end
    local pending = state.pending
    if pending[1] then Expire(now) end
    if not pending[1] or now - pending[1] < K.RESULT_MIN then
        ExtraResult(now, avoided, amount, crit)
        return
    end
    local swing = table.remove(pending, 1)
    state.resultAt, state.resultSwing = now, swing
    local told = state.landed[swing]
    state.landed[swing] = nil
    local wf = state.extra[swing]
    if wf then
        -- An extra attack's own result: what Windfury did, into its message.
        state.extra[swing] = nil
        local hits = wf.payload.hits
        -- Late, with a later swing of the player's waiting that is old enough to own this result
        -- (the off hand's, a fast weapon's): no amount rather than a white hit's.
        local later = false
        for i = 1, #pending do
            if not state.extra[pending[i]] and now - pending[i] >= K.RESULT_MIN then later = true end
        end
        if later then
            Decide("WFL", "late", "ambiguous", 0)
        elseif ns.DEV and not avoided and not wf.payload.lines and #hits < K.MAX_HITS then
            hits[#hits + 1] = { amount = amount, crit = crit }
            wf.payload.again = true
            EmitWindfury(wf.payload)
        end
    end
    -- In a group the result may be anyone's: retain the possible copy rather
    -- than subtracting another player's miss. Without own lines its separate
    -- Echo proof decides whether the eventual denominator is known. Where the
    -- player's own lines told whether it landed (D.OnSwingLanded), that stands: results are matched
    -- to swings by their order alone.
    if not avoided or ns.InGroup() or told ~= nil then return end
    local times = state.stack.times
    for i = #times, 1, -1 do
        if times[i] == swing then RemoveCopy(times, i); state.stack.at = times[#times] or 0 end
    end
end

-- Command's proc is a spellcast of the seal's own name with the swing it came on: in its frame, in
-- either order, or a tenth of a second after it. Apart from a swing, the same spellcast is the seal
-- being cast; taken for a proc by mistake it still needs a Holy hit of its own to count.
local function CommandProc(now)
    local cast, swing = state.commandCast, state.swingAt
    if not cast then return end
    -- Positive attachment has a short timing contract. Contrary evidence
    -- remains relevant until publication, including after a new swing/target.
    if state.commandRiskAt ~= cast then
        state.commandRiskAt = cast
        for _, pending in ipairs(state.sealPending) do
            local origin = pending.record
            if origin and cast >= pending.start
                and (pending.targetLost or origin ~= state.swingRecord or cast - pending.start > K.SAME_FRAME) then
                pending.commandRisks = pending.commandRisks or {}
                local extra = state.swingRecord and state.swingRecord ~= origin
                    and state.swingRecord.extra and state.swingRecord.target == pending.target
                pending.commandRisks[#pending.commandRisks + 1] = { at=cast, record=state.swingRecord, extra=extra }
            end
        end
    end
    if not swing or state.commandAt == cast then return end
    local lag = cast - swing
    if lag < -K.SAME_FRAME or lag > K.PROC_LAG then return end
    state.commandAt = cast
    local burst = state.burst or state.lostBurst
    if burst and burst.owned and not burst.dropped and now - burst.start <= K.LINK_AFTER
        and not (burst.atCast and swing >= burst.start) then Present(burst) end
end

local function Own(burst)
    burst.owned = true
    if burst.record and not burst.record.firstBurst then burst.record.firstBurst = burst end
    if ns.DEV then ns.count.burst = ns.count.burst + 1 end
    Present(burst)
end

-- An own attack. The swing event usually precedes its damage in the same frame; when it trails,
-- the burst that was waiting for it is shown now.
local function Trigger(now)
    state.triggerBefore = state.trigger
    state.trigger = now
    local burst = state.burst
    if burst and not burst.owned and not burst.dropped and not burst.onlyTick and Owned(burst.start, now) then
        -- A swing event that trails its hits by a moment is the swing the burst came of (AtSwing).
        -- Not one a quarter of a second later: that burst was a hit of its own (Retribution Aura).
        -- Only for that: hits later still stay bursts of their own, as before.
        if state.swingAt == now and now - burst.start <= K.SWING_TRAIL then
            burst.trailed, burst.record = now, state.swingRecord
        end
        Own(burst)
    end
end

-- An extra attack (Windfury's, or any other: Hand of Justice, Reckoning) known for the swing at
-- swing, n of them. Its swing lands right after the swing's own (forever-bugs #455: 12 ms later on
-- the server) and the seal that is up hits again with it: those hits fall into the swing's burst
-- and are no copies. So up to n hits of the burst that come after this sign are taken for the
-- extra attacks' (Heard); with the sign after them, or none, they count as before. A paladin's only.
-- One extra attack can have more than one sign (the game's text and its own swing event): each
-- kind of sign counts its own, and the most that one kind told is how many there were (Told).
local function Told(x, n, why)
    if why == "CT" then
        x.extraText = (x.extraText or 0) + n
    elseif why == "SX" then
        x.extraSwings = (x.extraSwings or 0) + n
    else
        x.extraProcs = (x.extraProcs or 0) + n
    end
    return math.max(x.extraText or 0, x.extraSwings or 0, x.extraProcs or 0)
end

local function ExtraAttack(swing, n, why)
    if not (ns.sealClass and swing) then return end
    -- With Command up, and known to be: an extra attack hits with it only by a proc, which its spell
    -- tells (SP2). Its swing event or the game's text takes no hit off the swing's own then, whose
    -- hits come after that event as often as before it (the first recording with Windfury,
    -- as in a first recording with Windfury: a copy of Righteousness and Command's own proc, the second after the
    -- extra attack's swing event; taken for its hit, the release was not shown).
    local seal = state.seal
    if why ~= "SP2" and seal and seal.chance and state.sealSure then
        ns.Trace("XA", why, 0)
        return
    end
    local burst = state.burst
    if burst and not burst.dropped and burst.swing == swing then
        burst.extraFrom = burst.extraFrom or burst.total
        burst.extraMax = Told(burst, n, why)
    else
        if state.extraAt ~= swing then
            state.extraAt, state.extraText, state.extraSwings, state.extraProcs = swing, nil, nil, nil
        end
        state.extraN = Told(state, n, why)
    end
    ns.Trace("XA", why, n, burst and burst.swing == swing and burst.total or 0)
end

-- Windfury Totem's extra attack, a paladin's (Forever; server log and videos, 64 procs):
-- it is a spell of the player's ("Windfury Totem", physical, with the player's own line), one cooldown
-- callback per proc and no swing event of its own, and the seal that is up hits once more with it,
-- some 30 ms after it landed. With no sign that hit was a copy to the count ("1/3" where no copy had
-- hit, twice in the videos) or made a closed group ambiguous (no card). The sign is both together, in
-- either order: the totem's callback within the swing's hit window, and an own physical spell hit on
-- the target in it. Its place among the swing's hits is where that attack landed, not where the
-- callback came. Avoided, the attack has no hit and brings no seal hit: no sign. With Command up the
-- extra attack hits only by a proc of its own, which its spell tells (ExtraAttack, SP2).
local function TotemLanded(now, kind)
    local record = state.swingRecord
    if not record or record.target ~= state.target or record.totemMiss
        or now - record.at < 0 or now - record.at > K.HIT_LAG_SURE then return end
    local command = state.sealSure and state.seal and state.seal.chance
    local burst = state.burst
    if not (burst and not burst.dropped and not burst.published and burst.record == record) then burst = nil end
    if command and not (burst and burst.release and burst.release.seal.always
        and burst.release.by == state.seal) then return end
    if kind == "cast" then record.totemCast = true; return end
    if kind ~= "totem" and kind ~= "free" then return end
    -- A readable hit takes precedence over any number of unnamed physical hits. Two of the
    -- same priority leave the place unknown, even when the callback came between the hits.
    if kind == record.totemKind then record.totemAmbiguous = true; return end
    if record.totemKind == "totem" then return end
    -- The proc can be delivered first in the same frame. An earlier frame belongs
    -- to the preceding attack; keep only a tie at this physical boundary.
    if record.totemProcAt ~= now then record.totemProcAt = nil end
    record.totemCommandAt = command and now or nil
    record.totemKind, record.totemAmbiguous = kind, nil
    record.totemFrom = burst and burst.total or 0
    record.totemPriorHit = burst and burst.hits[burst.total]
    record.totemBurst, record.totemStart = burst, burst and burst.start
end

function D.OnTotemExtra(now)
    if ns.Ledger then ns.Ledger.Totem(now, state.sealSure and state.seal) end
    if not ns.sealClass then return end
    state.sealTotemAt = now
    local record = state.swingRecord
    if not record or record.target ~= state.target
        or now - record.at < 0 or now - record.at > K.HIT_LAG_SURE then return end
    record.totemCd = now
end

function D.OnTotemMiss(now, event)
    -- A typed, readable miss for the totem's spell contradicts every inferred landed line.
    -- Keep it even if the callback, the competing damage, or the swing itself is still to come.
    state.totemMissAt, state.totemMissReason = now, K.SPELL_MISS_REASON[event] or event:match("^SPELL_MISSED_(%u+)$") or "avoided"
    local batch = state.weaponBatch
    if batch and batch.target == state.target and now <= batch.due then batch.totemMiss = state.totemMissReason end
    local record = state.swingRecord
    if record and record.target == state.target then record.totemMiss = true end
    for _, pending in ipairs(state.sealPending) do
        local previous = pending.record
        if previous and previous ~= record and previous.totemCd and previous.totemKind
            and pending.target == state.target then
            -- A new swing already owns the target. The late miss can contest a pending
            -- inference on the older swing, but cannot prove that all its Holy hits were copies.
            pending.countConflict = true
        end
    end
    if win.token and win.token.target == state.target then win.token.totemMiss = true end
end

-- Returns true when this is a new proc, false when it is one already shown. lines: the extra
-- attacks' own lines, where the player's lines told them (the window, below).
local function Windfury(now, source, count, lines, hand, family, origin)
    local previous = state.wf
    local confirmed = source == "cd" or source == "spell"
    local same = not family or not previous or (not previous.family and hand ~= 1)
        or (previous.family == family and previous.hand == hand)
    if origin and previous and (previous.origin or previous.family) and previous.origin ~= origin then same = false end
    -- A Stormstrike's totem proc (ShamanStormTotem) is never the next white swing's.
    if not origin and previous and type(previous.origin) == "table" and previous.origin.storm then same = false end
    if state.windfuryAt and now - state.windfuryAt < K.WF_REPEAT
        and same then
        if confirmed and previous and not previous.payload.confirmed then
            previous.payload.confirmed, previous.payload.named = true, true
            previous.family = family or previous.family
            previous.origin = origin or previous.origin
            previous.cdAt = now
            previous.payload._checkFamily = previous.family
            previous.payload.family = previous.family
            EmitWindfury(previous.payload)
        end
        return false
    end
    state.windfuryAt = now
    ns.Trace("WF", source, count)
    -- Lines held back for a sign that the proc came (WindowEnd) go with the first that does soon
    -- after their swing. A pair of results brings those of its own swing (ExtraResult). An extra
    -- attack's own swing event takes none: its line comes right after it (WindowEnd), so one
    -- that came before it is something else's.
    local heldAt = state.wfHeldAt
    if hand == nil and not lines and source ~= "pair" and source ~= "swing" and heldAt and now - heldAt <= K.WF_REPEAT then
        lines, state.wfHeldAt, state.wfHeldLines = state.wfHeldLines, nil, nil
        Decide("WFL", "R6+" .. source, "late", #lines)
    end
    -- A proc whose callback came after its target was lost (D.LostWeaponProc, the totem's same-frame
    -- branch) brings the anchor of its swing: the one there is now is the next target's.
    local held = state.wfAnchor
    state.wfAnchor = nil
    local payload = { eventAt = now, anchor = held and held.anchor or (ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()),
        away = held and true or nil, count = count,
        named = confirmed or (ns.DEV and ns.WindfuryLikely()), confirmed = confirmed, hits = {}, lines = lines,
        -- Only an origin told by the caller; the card shows the weapon's icon for "weapon" alone.
        family = family }
    state.wf = { at = now, payload = payload, source = source, target = state.target, hand = hand, family = family, origin = origin }
    payload._checkFamily, payload._checkWhy = family or (source == "cd" and "totem" or nil), ns.wfLinesWhy or "pending"
    -- The last few, for WindfuryLedger.lua: it knows a proc by the frame that named it.
    local recent = state.recentWf or {}
    state.recentWf = recent
    if #recent >= 4 then table.remove(recent, 1) end
    recent[#recent + 1] = state.wf
    EmitWindfury(payload)
    return true
end

-- A Totem proc can start at an instant melee attack without a white swing,
-- or at a replacement such as Heroic Strike. Keep that origin separate from
-- the weapon ICD and from the ordinary white-swing window. WCL B2 identifies
-- the abilities, not their client delivery: only this complete typed sequence
-- supplies an amount. Never manufacture a PLAYER_SWING for an instant cast.
local Totem = {}
function Totem.NamedTriggerHit(frame, name)
    if frame.missed or not frame.has[name] or frame.lines ~= 1 or frame.hits ~= 1 or frame.covered ~= 1 then
        return false
    end
    if #frame.names == 1 then return true end
    -- Judgement delivers both its recharge (20271, "j") and its damage spell ("J") in the hit's frame
    -- in Forever captures (IndependentHolyFrame, line 924).
    return name == "J" and frame.has.j and #frame.names == 2
        and frame.judgementCovered == 1 and frame.unnamedHits == 0
end

-- A landed Totem attack after Holy Strike/Judgement can proc the active seal even
-- with no white swing or Echo. Keep its hit separate from the swing/copy ledger.
function Totem.SpellSealHit(at, frame, amount, crit, spellProof, spellID)
    local cast = state.spellTotemSeal
    if not (cast.target == state.target and cast.physical and cast.physical < at
        and at - cast.physical <= K.SEAL_LAG and not cast.hit and frame
        and (not spellProof or (spellProof == "seal" and ns.SealHitSource(spellID) == cast.seal))) then return end
    local proc = state.commandProcAt
    local command = cast.seal.chance == true
    if command and not (proc and proc >= cast.physical and proc <= at) then return end
    if (state.reactiveHolyUntil and at <= state.reactiveHolyUntil)
        or (ns.ReactiveHolyRisk and ns.ReactiveHolyRisk()) then return end
    if cast.priorUntil and at <= cast.priorUntil then return end
    local hit = { amount = amount, crit = crit, frame = frame, order = frame.hits }
    cast.hit = hit
    local proof = ns.CaptureLogProof()
    ns.After(K.HIT_LAG_SURE, function()
        if cast.superseded or (state.spellTotemSeal ~= cast and not cast.lateKept)
            or state.target ~= cast.target or state.seal ~= cast.seal
            or state.swingAt ~= cast.swing or state.sealCastAt ~= cast.sealCast
            or state.sealTotemAt ~= cast.physical or cast.ambiguous or not ns.AllSealsOn()
            or (state.totemMissAt and state.totemMissAt >= cast.at)
            or not ns.LogProofValid(proof) or not ns.spellMissLines then return end
        local trigger
        for _, f in ipairs(state.nameFrames) do
            if f.at >= cast.at and f.at < cast.physical and Totem.NamedTriggerHit(f, cast.name) then trigger = true end
            if f.at >= cast.at and f.at <= at + K.PROC_LAG and f.missed then return end
            if f.has.T and f.unbacked and math.abs(f.at - at) <= K.CONS_TICK then return end
            if f.at >= cast.physical and f.at <= cast.physical + K.SEAL_LAG
                and f ~= frame and f.hits > 0 and not IndependentHolyFrame(f, "T") then return end
        end
        if not trigger or frame.lines ~= 1 or frame.hits ~= 1 then return end
        local burst = { swing = cast.at, proc = command and proc, spellTotem = true, lateCastAt = cast.lateKeptAt }
        if NamedSeal(hit, ns.Now(), burst) ~= (command and "C" or "R") then return end
        if ns.Ledger and not ns.Ledger.Claim({ hits = { hit } }) then return end
        ns.Emit("seal", { hits = { hit }, eventAt = at, anchor = cast.anchor, logProof = proof,
            single = true, extraAttack = true, silent = true, plain = not command, command = command and 1 or 0,
            count = 1, heard = 1, own = 0, name = cast.seal.name, icon = cast.seal.icon, crit = crit })
    end)
end

function Totem.Current(now)
    local c = state.totemTrigger
    if c and c.owner == state and c.target == state.target and now >= c.at and now <= c.due then return c end
end

local function HasSpellCandidate(target, at, tail)
    for _, e in ipairs(state.physLines or {}) do
        if e.target == target and not e.used
            and (e.kind == "totem" or e.kind == "free")
            and e.at >= at - K.SAME_FRAME and e.at <= at + (tail or K.TYPED_TAIL) then
            return true
        end
    end
    return false
end

-- When a trailing Windfury Totem callback arrived after a white extra swing (or an announced
-- SPELL_EXTRA_ATTACKS extra swing owns the white line) and the window held a physical cast,
-- an uncertain hit, an unused free/totem spell hit, or an opaque spell miss within BURST_GAP
-- of the callback, never fall back to the white extra swing (e.g. HoJ) as Totem damage.
local function TrailingSpellConflict(target, at, extraAt, wf, tail, extraAnnounced)
    if ns.wfAmounts or not (wf and extraAt) then return false end
    local cdAt = wf.cdAt or wf.at
    if not cdAt then return false end
    if cdAt <= extraAt and not extraAnnounced then return false end
    -- An announced white extra swing (e.g. HoJ) never belongs to a Windfury Totem proc when the
    -- callback arrived at/after that extra swing, or whenever spell miss lines are switched off
    -- (so an unlogged Totem miss cannot fall back onto the white extra swing).
    if extraAnnounced and (cdAt >= extraAt or not ns.spellMissLines) then return true end
    local hi = math.max(at + K.HIT_LAG_SURE, at + (tail or K.TYPED_TAIL))
    for _, e in ipairs(state.physLines or {}) do
        if e.target == target and not e.used and e.at >= at - K.SAME_FRAME and e.at <= hi then
            if e.kind == "cast" or e.kind == "uncertain hit"
                or (e.kind == "unknown miss" and math.abs(e.at - cdAt) <= K.BURST_GAP)
                or ((e.kind == "free" or e.kind == "totem") and (e.at > extraAt or extraAnnounced)) then
                return true
            end
        end
    end
    return false
end

function Totem.Finish(c)
    if c.owner ~= state or state.totemTrigger ~= c then return end
    state.totemTrigger = nil
    local wf = c.wf
    if not wf then return end
    local extra = c.extra
    if ns.lineTyped and ns.wfLinesOn and (not c.logProof or ns.LogProofValid(c.logProof)) then
        -- On Forever 1.60.1 Windfury Totem emits a protected SPELL_DAMAGE line rather than a
        -- white extra swing (c.extra). Release the waiter from namedOnly when no white extra
        -- swing arrived, when the extra swing was announced (Thrash Blade / HoJ), or when a
        -- verified free/totem spell candidate is already present in this trigger window.
        local allowFree = extra == nil or c.extraAnnounced == true
            or HasSpellCandidate(c.target, c.at, K.TYPED_TAIL)
        local extraOwn = c.extraAnnounced == true and extra ~= nil and extra.line ~= nil
        if Totem.Resolve(c.at, wf, c.target, c.logProof, K.TYPED_TAIL, c.target ~= state.target,
            not allowFree, false, extraOwn) then return end
        if allowFree and Totem.HasActiveWaiter(c.target) then return end
    end
    local root, roots = nil, 0
    for _, entry in ipairs(c.spells) do
        if not entry.excluded then
            roots = roots + 1
            root = entry
        end
    end
    local safe = not c.bad and c.target == state.target and ns.lineTyped and ns.wfLinesOn
        and roots == 1 and root.paired and root == c.extraRoot
        and c.mains == (c.kind == "replacement" and 2 or 1)
        and (c.kind ~= "replacement" or c.rootSwing)
        and extra and extra.line and not wf.payload.lines
    if not safe then CheckHold(wf.payload, "ambiguous"); return end
    local function publish()
        if c.owner ~= state or wf.totemResolved or wf.payload.lines
            or not (ns.lineTyped and ns.wfLinesOn)
            or (c.logProof and not ns.LogProofValid(c.logProof)) then return end
        local away = c.target ~= state.target
        if Totem.Resolve(c.at, wf, c.target, c.logProof, K.TYPED_TAIL, away, true) then return end
        local deferTo = Totem.DeferredUntil(wf)
        if wf.totemResolved then return end
        if deferTo then
            ns.After(math.max(0.001, deferTo - ns.Now() + 0.001), publish)
            return
        end
        if TrailingSpellConflict(c.target, c.at, extra.at, wf, K.TYPED_TAIL, c.extraAnnounced) then
            CheckHold(wf.payload, "ambiguous")
            return
        end
        if not ns.spellMissLines and wf.target == c.target and ns.Now() < c.at + K.HIT_LAG_SURE then
            wf.inferredWhite = true
            Totem.Resolve(c.at, wf, c.target, c.logProof, K.TYPED_TAIL, away, true)
        end
        wf.payload.lines, wf.payload.again, wf.payload.count = {extra.line}, true, nil
        wf.payload._checkWhy = nil
        wf.payload.away = away or wf.payload.away
        EmitWindfury(wf.payload)
        Decide("WFL", "melee+totem", "shown", 1)
    end
    -- Hold the inferred white extra line until HIT_LAG_SURE when spell miss lines are enabled
    -- or the callback trailed the extra swing, so a late named totem result wins cleanly.
    local cdAt = wf.cdAt or wf.at
    local waitUntil = (ns.spellMissLines or (cdAt and extra.at and cdAt > extra.at))
        and (c.at + K.HIT_LAG_SURE) or 0
    if ns.Now() >= waitUntil then publish()
    else ns.After(math.max(0, waitUntil - ns.Now()), publish) end
end

function Totem.Cast(now, proc, kind)
    local c = Totem.Current(now)
    if c then
        c.last = nil
        if not proc then c.bad = true end -- two possible roots, or a competing cast
        return
    end
    if not (kind and ns.lineTyped and ns.wfLinesOn) or ns.wfAmounts then return end
    -- An attack inside an existing white root's window may replace its EXTRA.
    -- Preserve that established path; this context is for a separate root only.
    if state.mainAt and now-state.mainAt <= K.TYPED_TAIL
        and not (kind == "replacement" and state.mainAt == now) then return end
    c = {at=now, due=now+K.TYPED_TAIL, owner=state, target=state.target,
        kind=kind, mains=0, spells={}, logProof=ns.CaptureLogProof()}
    -- PLAYER_SWING and the replacement's cast can arrive in either order.
    -- Account for the root already received in this exact frame only.
    if kind == "replacement" and state.mainAt == now then c.mains, c.rootSwing = 1, true end
    -- An off-hand event can precede the cast in this very frame. Its later
    -- white line must not become the main-hand extra's when that extra missed.
    local offhand = state.hands[1]
    if offhand and offhand.at == now then c.bad = true end
    state.totemTrigger = c
    ns.After(K.TYPED_TAIL+.01, function() Totem.Finish(c) end)
end

function Totem.Swing(now, main)
    local c = Totem.Current(now)
    if not c then return false end
    c.last = nil
    if not main then c.bad = true; return "blocked" end
    c.mains = c.mains+1
    if c.kind == "replacement" and c.mains == 1 then
        c.rootSwing = now == c.at
        if not c.rootSwing then c.bad = true end
        return "root"
    else
        if c.extra then c.bad = true end
        c.extra, c.extraRoot = {at=now}, c.root
        if not c.root then c.bad = true end
    end
    return "extra"
end

function Totem.Line(now, text, kind, event)
    local c = Totem.Current(now)
    if not c then return end
    c.last = nil
    if kind == "kill" then c.bad = true; return end -- no readable destination on the line
    if kind ~= "own" then return end
    if event == "SPELL_DAMAGE" then
        if #c.spells >= K.WIN_LINES then c.bad = true; return end
        local entry = {at=now}
        c.spells[#c.spells+1], c.last = entry, entry
    elseif event and (K.SPELL_MISS_REASON[event] or event:match("^SPELL_MISSED")) then
        c.bad = true -- a missed root and another physical spell are not a landed root
    elseif event == "SWING_DAMAGE" or event == "SWING_MISSED" then
        local extra = c.extra
        if not extra or extra.at ~= now or extra.line or event ~= "SWING_DAMAGE" then c.bad = true
        else extra.line, c.last = text, extra end
    elseif event == "SPELL_EXTRA_ATTACKS" then
        c.extraAnnounced = true
        ConfirmExtraLine(c)
    end
end

function Totem.Hit(now, action, school, foreign)
    local c = Totem.Current(now)
    if not c then return end
    local entry = c.last
    c.last = nil
    if not entry or entry.at ~= now then return end
    if entry == c.extra then
        if foreign then c.bad = true end
        return -- an extra's delayed target amount is never used
    end
    if foreign or action ~= "WOUND" or type(school) ~= "number" or school % 2 ~= 1 then
        entry.excluded = true
    elseif now == c.at and not c.extra then
        entry.paired, c.root = true, entry
    end
end

function Totem.Break(now)
    local c = Totem.Current(now)
    if c then c.last = nil end
end

function Totem.Confirm(now)
    local c = Totem.Current(now)
    if not c then return false end
    -- The named event proves a proc at this known attack, even if its damage
    -- remains ambiguous. Only the amount waits for the full window to close.
    if not c.wf then
        if ns.DEV then ns.count.extraSpell = ns.count.extraSpell + 1 end
        c.confirmAt = now
        Windfury(now, "cd", nil, nil, nil, "totem", c)
        c.wf = state.wf
        if c.wf then
            c.wf.family, c.wf.cdAt = "totem", now
            state.lastTotemProcAt, state.lastTotemTriggerAt, state.lastTotemProcTarget = now, c.at, c.target
            Totem.CapWaiters(c.target, c.at, c.wf)
            Totem.Resolve(c.at, c.wf, c.target, c.logProof, K.TYPED_TAIL, false, true)
        end
        ConfirmExtraLine(c)
    end
    return true
end

-- A physical result on the target that no swing waits for (Result), right after a swing's own:
-- an extra attack's, which comes without a swing event of its own. Two results this close are a
-- swing and its extra attack (Forever Totems found the same on this client; a third is the same
-- proc). Not in the frame of a swing, where a result is a proc's (Command's copies, Strength of
-- Stone), and not right after a cast of the player's, whose own blow lands beside the swing
-- (Holy Strike, Stormstrike). Only where Windfury can be had: the amounts are secret, so a bleed
-- ticking right after a swing (Rend) cannot be told from a blow. And alone only: in a group the
-- result can be anyone's, and so can the free lines of a window be other things than extra
-- attacks (WindowEnd): two weak signs do not make one. Alone it brings the lines held for its swing.
-- Once Windfury Weapon's cooldown event has told a proc (CooldownSign), it tells every proc of the
-- weapon at its swing: a pair without it is someone else's blow (a player not in the group, a
-- creature fighting beside), and only adds what the extra attack did to a message that stands.
function ExtraResult(now, avoided, amount, crit)
    local last, swing = state.resultAt, state.resultSwing
    if not last or now - last > K.PAIR_GAP or state.pending[1] then return end
    if (state.swingAt and now - state.swingAt <= K.PROC_LAG) or (state.castAt and now - state.castAt <= K.CAST_GUARD) then return end
    -- In a group first: there every blow on the target comes this way, and asking who is in the
    -- group goes through all of it.
    if ns.InGroup() then
        if ns.db.trace and ns.WindfuryLikely() then Decide("WFL", "pair", "group", 0) end
        return
    end
    if not ns.WindfuryLikely() then return end
    local wf = state.wf
    local known = wf and wf.at >= swing - K.SAME_FRAME
    -- Confirmed lines already tell both the amount and the number of strikes. Later target
    -- results include the main swing and unrelated hits; none may change that count.
    if known and wf.payload.lines then return end
    -- A generic imbue (Flametongue, Rockbiter) and two physical results prove no Windfury.
    -- The old pair heuristic remains available only in development recordings.
    if not ns.DEV and not known then return end
    if (state.cdSeen or state.sxSeen) and not known then
        Decide("WFL", "pair", state.sxSeen and "sx" or "nocd", 0)
        return
    end
    local lines = state.wfHeldAt == swing and state.wfHeldLines or nil
    if lines then state.wfHeldAt, state.wfHeldLines = nil, nil end
    state.resultAt = now
    -- The message of this swing's proc, when another sign made it already (the game's text).
    if not known then
        if not Windfury(now, "pair", nil, lines) then return end
        wf = state.wf
    elseif lines and not wf.payload.lines then
        wf.payload.lines, wf.payload.again = lines, true
    end
    -- What the extra attack did: alone its result is the player's own (a shaman, ns.wfAmounts).
    -- Not where Windfury Weapon's cooldown event signed this swing's proc: its strikes come late,
    -- 0.4 and 0.6 s after the swing, and the swing's own hit between them (0.45 s with a one-hander;
    -- Forever Simple Combat Text 0.20.1, seen on 1.60.1.70532). By their order a result may be the
    -- swing's own, and the weapon's strikes are told by their lines alone (WeaponLines).
    local cd = state.weaponCdAt
    local signed = cd ~= nil and cd >= swing - K.SAME_FRAME and cd - swing <= K.PROC_LAG
    if signed then
        Decide("WFL", "pair", "signed", 0)
        return
    end
    wf.pairs = math.min(K.STRIKES_MAX, (wf.pairs or 0) + 1)
    if wf.pairs > 1 then wf.payload.count, wf.payload.again = wf.pairs, true end
    local hits = wf.payload.hits
    if ns.DEV and ns.wfAmounts and not signed and not avoided and not wf.payload.lines and #hits < K.MAX_HITS then
        hits[#hits + 1] = { amount = amount, crit = crit }
        wf.payload.again = true
    end
    if wf.payload.again then EmitWindfury(wf.payload) end
    Decide("WFL", "pair", lines and "lines" or "shown", lines and #lines or 0)
end

-- An extra attack by its swing. The first makes the message; a further one right after it (a
-- shaman's own Windfury strikes twice) counts up in it. Its result is awaited for the amount.
local function ExtraSwing(now)
    local wf = win.token and win.token.target == state.target and win.token.wf
    local fresh = false
    if not (wf and now - wf.at <= K.WF_REPEAT) then
        fresh = Windfury(now, "swing")
        wf = state.wf
    end
    if not (wf and now - wf.at <= K.WF_REPEAT) then return end
    wf.swings = (wf.swings or 0) + 1
    -- HoJ/Reckoning can add white swings after a weapon proc. Once its own
    -- lines identify the displayed strikes, those generic swings cannot count them.
    if not fresh and wf.swings > 1 and not wf.payload.lines then
        wf.payload.count, wf.payload.again = wf.swings, true
        EmitWindfury(wf.payload)
    end
    -- Alone, a physical hit on the target is the player's own. In a group it is anyone's, and
    -- nothing the client tells says whose: no amount is shown there.
    if ns.DEV and ns.wfAmounts and not ns.InGroup() then state.extra[now] = wf end
    -- The client shows Windfury's extra attacks as swings of their own: a pair of results is no
    -- proc from here on (ExtraResult), only the last swing's result and the next one's.
    state.sxSeen = true
end

-- Windfury's proc as a cooldown event of the player's, bound to the main hand swing it came on:
-- in that swing's frame or a moment after it, one sign per swing.
-- id: the spell the event named. Only the weapon's tells that a pair without it is no proc of the
-- weapon's (ExtraResult): the totem's comes for another shaman's totem, and says nothing of it.
local function WeaponRecord()
    local batch, probe = state.weaponBatch, state.weaponProbe
    local record = batch and batch.record or state.hands[0]
    if probe and probe.target == state.target and (not record or probe.at > record.at) then record = probe end
    return record
end

-- Every raw callback of the weapon's proc, in or out of a fight, newest last.
-- A cooldown's end comes CD_END after its start (give or take CD_SLACK); a
-- callback with none of those before it, seen while the addon was listening
-- for at least that long, cannot be an end. Forever's client tracks no
-- readable cooldown for 439440 (a shaman's test: isActive false at
-- every proc) and its combat lines carry no readable link: this is the sign
-- left there.
local weaponRaw = { times = {} }
function D.WeaponRaw(now)
    local times = weaponRaw.times
    while times[1] and now-times[1] > K.CD_END+K.CD_SLACK+1 do table.remove(times, 1) end
    times[#times+1] = now
end
-- Whether a raw callback at "at" (already noted) may be the end of an earlier one.
local function WeaponMaybeEnd(at)
    local since = weaponRaw.since
    if not since or at-since < K.CD_END+K.CD_SLACK then return true end
    for _, x in ipairs(weaponRaw.times) do
        local gap = at-x
        if gap >= K.CD_END-K.CD_SLACK-.000001 and gap <= K.CD_END+K.CD_SLACK+.000001 then return true end
    end
    return false
end
-- The player's readable kill of a unit that is not the target (Events.lua, PARTY_KILL): the own
-- line right before its kill line in this frame hit that unit, not the proc's target.
-- A spell of the player's with a cast time or a flight (Lightning Bolt, Chain Lightning): its hit
-- may land among a later swing's strikes (Events.lua).
function D.OnFlightCast(now) state.flightCastAt = now end

function D.OnOtherKill(now)
    local batch = state.weaponBatch
    if not batch then return end
    for i = #batch.lines, 1, -1 do
        local e = batch.lines[i]
        if e.at ~= now then break end
        if e.killLine then e.otherKill = true; break end
    end
end

function D.WeaponListening(now, on)
    if on then weaponRaw.since = weaponRaw.since or now
    else weaponRaw.since, weaponRaw.times = nil, {} end
end

-- Polls and event responses can both prove inactivity, but only for the
-- currently observed attack. This is a veto, never a positive proc signal.
function D.ObserveWeaponInactive(now)
    local record = WeaponRecord()
    if record and record.target == state.target and now >= record.at and now - record.at <= K.PROC_LAG then
        record.weaponCandidate, record.weaponInactive = nil, true
        state.weaponWait = nil
    end
end

-- A raw weapon callback may be the END of a cooldown. Candidates carry only
-- evidence; this is the sole transition to accepted proc state, for events,
-- same-frame waits, named casts and API edges alike. Never start an ICD from
-- the delayed sample's time. The last observation bounds the possible end too.
-- lost: the record of a swing whose target was lost in its own frame (D.LostWeaponProc).
local function ConfirmWeapon(now, record, candidate, api, lost)
    if not record or (record.target ~= state.target and not lost) or candidate.target ~= state.target
        or candidate.owner ~= state or now-record.at < 0 or now-record.at > K.PROC_LAG then return false end
    if record.wf then return true end
    if api and record.blocked then return false end
    local origin, previous = record.at, state.weaponLastProc
    if previous and origin-previous < K.CD_END then
        RecNote(now, "=cd:icd")
        if check.active then check.weapon.why.icd = check.weapon.why.icd + 1 end
        if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, now, nil, candidate.at) end
        return false
    end
    if not (api or candidate.fresh) then
        if record.weaponInactive and candidate.active ~= true then
            RecNote(now, "=cd:inactive")
            if check.active then check.weapon.why.inactive = check.weapon.why.inactive + 1 end
            return false
        end
        -- The first unreadable callback could be a cooldown ending after
        -- login. It cannot establish its own history. A readable active
        -- state or an independently identified strike can resolve that
        -- candidate; absent evidence stays silent, however often repeated.
        if not previous and candidate.active ~= true and
            not record.weaponIdentified and not candidate.quiet then
            RecNote(now, "=cd:first-unreadable")
            if check.active then check.weapon.why["first-unreadable"] = check.weapon.why["first-unreadable"] + 1 end
            return false
        end
        local ending = state.weaponLastSign or previous
        if previous and candidate.at <= ending + K.CD_END + K.CD_SLACK + .000001 then
            if check.active then check.weapon.why.icd = check.weapon.why.icd + 1 end
            if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, now, nil, candidate.at) end
            return false
        end
    end
    state.weaponLastProc, state.weaponLastSign = origin, candidate.at
    state.weaponCdAt, state.cdSeen = origin, true
    if win.at == origin then win.weaponCd = true end
    if check.active then
        if check.lastProc > 0 then
            local gap = origin-check.lastProc
            if check.gap == 0 or gap < check.gap then check.gap = gap end
        end
        check.lastProc = origin
        if api and not candidate.event then check.apiProcs = check.apiProcs + 1 end
        if record.storm then check.storm = check.storm + 1
        elseif not record.named then check.white = check.white + 1 end
    end
    if ns.DEV then ns.count.extraSpell = ns.count.extraSpell + 1 end
    Windfury(now, "cd", nil, nil, 0, "weapon")
    if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, now, origin, candidate.at) end
    state.wf.hand, state.wf.family = 0, "weapon"
    record.wf, record.procAt = state.wf, api and origin or candidate.at
    record.weaponCandidate = nil
    state.weaponWait = nil
    return true
end

local function BindWeapon(now, candidate)
    local record = WeaponRecord()
    if not record or record.target ~= state.target or now-record.at < 0 or now-record.at > K.PROC_LAG then return false end
    record.weaponCandidate = candidate
    return ConfirmWeapon(now, record, candidate, candidate.edge)
end

local function WeaponWait(now)
    local candidate = state.weaponWait
    if candidate and candidate.at == now then
        state.weaponWait = nil
        BindWeapon(now, candidate)
    end
end

local function CooldownSign(now)
    local latest = state.hands[0]
    local record = latest
    if record then record = record.root or record end
    local swing = record and record.at
    if not swing or now-swing < 0 or now-swing > WindowTail() then return false end
    -- A melee ability cast strictly after this white swing (> SAME_FRAME, e.g. Bloodthirst/Whirlwind
    -- within 230 ms) should own a subsequent Windfury Totem callback via LooseTotem rather than
    -- binding it back onto the older white swing, unless the white swing already has an extra or hit.
    if not ns.wfAmounts and state.wfCdRecord ~= record and state.totemCastAt
        and state.totemCastAt > swing + K.SAME_FRAME and now >= state.totemCastAt
        and now - state.totemCastAt <= K.PROC_LAG and (win.extras or 0) == 0
        and not HasSpellCandidate(state.target, swing, math.max(0, state.totemCastAt - swing - K.SAME_FRAME)) then
        return false
    end
    if state.wfCdRecord == record then
        -- An announced non-Windfury extra swing (e.g. Thrash Blade / HoJ) in this window can
        -- itself trigger a second Forever Windfury Totem spell proc via LooseTotem.
        if not ns.wfAmounts and latest ~= record and latest.target == state.target
            and win.token and win.token.extraAnnounced
            and now >= latest.at and now - latest.at <= K.PROC_LAG
            and latest.at ~= state.totemExtraUsedAt then
            state.totemExtraUsedAt = latest.at
            return false
        end
        -- A second callback on the same root is not a second proc. A chained
        -- proc needs a distinct landed extra/root followed by another swing.
        -- Keep the sign pending: duplicate callbacks alone never sound.
        if latest ~= record and latest.target == state.target and latest.at > (state.totemSignAt or math.huge)
            and now > latest.at and now-latest.at <= K.PROC_LAG and not state.totemChain then
            state.totemChain = {at=now, root=latest, owner=state, target=state.target, epoch=win.epoch,
                previous=state.wf, previousToken=win.token, logProof=ns.CaptureLogProof and ns.CaptureLogProof()}
            local c = state.totemChain
            if win.typed and win.extras == 1 and not win.typedExtraBad then
                for i=1,win.n do
                    if win.event[i] == "SWING_DAMAGE" and win.kind[i] == "extra" and win.time[i] == latest.at then
                        if c.rootLine then c.bad=true end
                        c.rootLine=win.text[i]
                    end
                end
            end
            ns.After(K.PROC_LAG+.01, function() if state.totemChain == c then state.totemChain=nil end end)
            return true
        end
        -- A new non-proc cast after this swing (including one cast between swing and its first CD)
        -- can trigger a separate loose totem proc once. Without one, absorb the duplicate callback.
        if state.totemCastAt and state.totemCastAt > swing and state.totemCastAt ~= state.totemCastUsedAt
            and now >= state.totemCastAt then
            state.totemCastUsedAt = state.totemCastAt
            return false
        end
        if record.totemWf and record.totemWf.totemResolved and ns.OnWindfurySpellResolved then
            pcall(ns.OnWindfurySpellResolved, now)
        end
        return true
    end
    state.wfCdRecord, state.wfCdSwing = record, swing
    state.totemSignAt = now
    if ns.DEV then ns.count.extraSpell = ns.count.extraSpell + 1 end
    Windfury(now, "cd", nil, nil, nil, "totem", record)
    if state.wf then
        state.wf.family = "totem"
        state.wf.cdAt = now
        local root = record.root or record
        root.totemWf = state.wf
        if not ns.wfAmounts then
            state.lastTotemProcAt, state.lastTotemTriggerAt, state.lastTotemProcTarget = now, swing, state.target
            Totem.CapWaiters(state.target, swing, state.wf)
        end
        if win.token and win.token.target == state.target and now - win.at <= WindowTail() then
            win.token.wf = state.wf
            if not ns.wfAmounts and win.typed then
                Totem.Resolve(win.at, state.wf, win.token.target, win.token.logProof, WindowTail(), false, true)
            end
        end
        ConfirmExtraLine(win.token)
    end
    return true
end

local function ChainSwing(now, record, previous)
    local c = state.totemChain
    if not c or c.owner ~= state or c.epoch ~= win.epoch or c.target ~= state.target or c.root ~= previous
        or now <= c.at or now-c.at > K.PROC_LAG then return false end
    state.totemChain = nil
    state.wfCdRecord, state.wfCdSwing, state.totemSignAt = previous, previous.at, c.at
    Windfury(c.at, "cd", nil, nil, nil, "totem", previous)
    c.wf, c.extraAt, record.root = state.wf, now, previous
    previous.totemWf, state.chainDisplay = state.wf, c
    -- Snapshot the first, already completed extra frame. Its original 200ms
    -- deadline remains unchanged even while the next proc gets its own root.
    local first = c.previous
    if c.rootLine and not c.bad and first and c.previousToken then
        local owner, token = state, c.previousToken
        ns.After(math.max(0, token.at+K.WF_TAIL+.01-now), function()
            if state ~= owner or c.epoch ~= win.epoch or first.payload.lines or not ns.wfLinesOn then return end
            if c.logProof and not ns.LogProofValid(c.logProof) then return end
            first.payload.lines, first.payload.again = {c.rootLine}, true
            first.payload.away = first.target ~= state.target or first.payload.away
            EmitWindfury(first.payload)
        end)
    end
    ns.After(math.max(K.FRAME_LATER, previous.at+K.WF_TAIL+.01-now), function()
        if state ~= c.owner or c.epoch ~= win.epoch or not ns.wfLinesOn or c.bad or not c.line or not c.rootLine then return end
        if c.logProof and not ns.LogProofValid(c.logProof) then return end
        c.wf.payload.lines, c.wf.payload.again = {c.line}, true
        c.wf.payload.away = c.target ~= state.target or c.wf.payload.away
        EmitWindfury(c.wf.payload)
    end)
    return true
end

-- Proc confirmation also works with the line renderer off. Reuse the ordinary
-- swing record; only a Stormstrike without a line collector needs a new one.
-- This supplies no amount and cannot waive the collector's separate proof.
function D.PrepareWeaponProbe(now, storm)
    if not ns.wfAmounts then return end
    local batch = state.weaponBatch
    local record = batch and batch.record.at == now and batch.record or state.hands[0]
    if storm and not (record and record.at == now) then record = {at=now,target=state.target,storm=true} end
    if not record or record.at ~= now then return end
    if storm then record.storm = true end
    state.weaponProbe = record
    WeaponWait(now)
end

-- NeverSecret isActive rose inside this particular trigger's bounded probe.
-- A delayed API sample can follow the strike lines; it signs the trigger, not
-- the line that happened to precede the sample. The event path shares the ICD
-- and record.wf, so either arrival order accepts exactly one proc.
function D.OnWeaponActive(now, at)
    local record = WeaponRecord()
    at = at or (record and record.at) -- trusted generic cooldown notification
    if not record or record.target ~= state.target or record.at ~= at
        or record.blocked or record.wf or now-at < 0 or now-at > K.PROC_LAG then return false end
    local candidate = record.weaponCandidate or { at=now, target=state.target, owner=state }
    return ConfirmWeapon(now, record, candidate, true)
end

-- The weapon's strikes at a swing, once its frame and the moment after it are over: what they
-- did goes into the proc's message, made by the weapon's cooldown event where it came, or by the
-- strikes themselves. With that event, or as the pair below: a single physical hit in a swing's
-- moment may be anyone's (a player outside the group, an escort), and a shaman with Flametongue
-- or Rockbiter on the weapon would see it as Windfury. In a group a
-- blow of someone else's can follow an own line of the swing's moment as well.
-- Where a strike was taken for an older swing's result (WeaponStrike), the rest is no amount:
-- one of two would pass for the proc's whole damage.
-- The unsigned pair was inferred from server timestamps (two strikes 29 to 34 ms after the
-- swing); these do not identify client results. Flametongue/Rockbiter count as an imbue too,
-- and another player's pair reads alike even when solo. Keep that hypothesis in development
-- only, never as public proof of Windfury.
local function StrikesEnd(s)
    if state.strikes ~= s then return end
    state.strikes = nil
    if not s then return end
    local now = ns.Now()
    local cd = state.weaponCdAt
    local signed = cd ~= nil and cd >= s.swing - K.SAME_FRAME and cd - s.swing <= K.PROC_LAG
    -- A cast of the player's after the strikes came, still in their moment: Stormstrike's blows
    -- may come before its cast event, and two of them would pass for the pair.
    local cast = state.castAt
    if cast and cast >= s.swing - K.CAST_GUARD and cast <= now then s.cast = true end
    local proc = state.procCastAt
    if proc and proc >= s.swing - K.SAME_FRAME and proc <= now then s.cast = true end
    -- Off once the event has signed a proc at a swing (cdSeen), not by one apart from any swing.
    local pair = ns.DEV and not signed and not state.cdSeen and s.n == K.STRIKES_MAX and not s.over and #s.hits > 0
        and s.lastAt - s.firstAt <= K.SAME_FRAME and not (s.blocked or s.cast or s.foreign)
        and ns.WeaponImbued()
    if not (signed or pair) then
        Decide("WFS", "nocd", "none", s.n)
        return
    end
    if s.blocked or s.cast or s.foreign or s.over or (signed and s.unowned) then
        Decide("WFS", "older", "none", s.n)
        s.hits, s.missed = {}, nil
    elseif signed and (ns.InGroup() or not ns.DEV) then
        -- In a group, with the weapon's event: its strikes' hits come late (WeaponLines), so a
        -- physical result in the swing's moment, even right behind an own line, is someone else's
        -- or a spell's; the strikes' amounts come from their lines alone.
        Decide("WFS", "group", "none", s.n)
        s.hits, s.missed = {}, nil
    end
    local wf = state.wf
    if not (wf and wf.at >= s.swing - K.SAME_FRAME and now - wf.at <= K.WF_REPEAT) then
        if not Windfury(now, "strike") then
            Decide("WFS", "repeat", "none", s.n)
            return
        end
        wf = state.wf
    end
    -- The extra swings the client showed for this proc (ExtraSwing), before the strikes or after
    -- them: their damage is here, and no later result is waited for in their name (LateExtra),
    -- which could only add someone else's.
    local pending = state.pending
    for i = #pending, 1, -1 do
        if state.extra[pending[i]] == wf then
            state.extra[pending[i]] = nil
            table.remove(pending, i)
        end
    end
    local payload = wf.payload
    -- Struck by the weapon's own special attack: Windfury Weapon's, whatever the imbue's type reads.
    payload.named = true
    local hits = payload.hits
    for i = 1, #s.hits do
        if #hits < K.MAX_HITS then hits[#hits + 1] = s.hits[i] end
    end
    -- "×2" only where both landed: the headline holds one figure per strike that did.
    if #s.hits > 1 then payload.count = math.max(payload.count or 0, #s.hits) end
    -- Not one of them landed: the way the first missed, as the client told it (Dodge, Parry, Miss).
    if #s.hits == 0 and s.missed and not payload.lines then payload.reason = s.missed end
    -- The target changed since the strikes: the message would stand at the new one.
    if s.target ~= state.target then payload.away = true end
    payload.again = true
    EmitWindfury(payload)
    Decide("WFS", signed and "cd" or "pair", #s.hits > 0 and "shown" or (s.missed and "missed" or "none"), s.n)
end

-- A proc's cast of the player's (Events.lua, PROC_IDS), not the weapon's own: its blows may be
-- physical and fall in a swing's moment as a pair does (Strength of Stone, twice in the
-- recordings). The strikes of that moment then tell no amount (StrikesEnd).
function D.OnProcCast(now, id)
    if K.WEAPON_CD[id] then return end
    state.procCastAt = now
    state.castLineAt, state.castLineHit = now, false   -- its own line follows (SpellLine)
    local batch = state.weaponBatch
    if batch then
        if now - batch.record.at >= 0 and now - batch.record.at <= K.WEAPON_TAIL then batch.record.blocked = true end
    end
end

-- A physical result on the target in the moment of the player's own swing, for a shaman: one of
-- Windfury Weapon's strikes (WEAPON_CD above). The swing's own result comes with the animation,
-- 0.6 s on at the earliest, so nothing else of the player's lands there but a cast's blow
-- (Stormstrike, whose strikes are left out: its own and the weapon's cannot be told apart). In a
-- group the signed line form is used instead. Alone each signed hit still needs its own line:
-- being solo does not identify its source. Where an older swing still
-- waits for its result (a fast weapon, the off hand) a result without the player's own line may
-- be that swing's, a white hit having no line right before it: it is left to it, and the proc
-- shows no amount (StrikesEnd). Only a swing old enough for its result to come (RESULT_MIN): where
-- the client shows the proc as an extra swing a moment after the swing that procced it (Hanhar's
-- second PLAYER_SWING), that swing waits for its own result too, which comes with its animation
-- 0.6 s on, and held up every strike of every proc. Returns true where the result was taken here.
local function WeaponStrike(now, action, amount, crit, own)
    local swing = state.swingAt
    if not swing or now - swing < 0 or now - swing > K.PROC_LAG then return false end
    if state.swingMain == false then return true end
    local first = state.pending[1]
    if first and first < swing - K.SAME_FRAME and now - first >= K.RESULT_MIN and own ~= true then
        local s = state.strikes
        if s and s.swing == swing then
            s.blocked = true
        else
            state.strikeBlocked = swing
        end
        return false
    end
    -- After a change of target its results are the new one's, which the swing did not strike.
    if state.swingTarget ~= state.target then return true end
    -- A cast shortly before the swing too: Stormstrike's own blows may trail its cast event.
    local cast = state.castAt
    if cast and cast >= swing - K.CAST_GUARD and now - cast <= K.CAST_GUARD then return true end
    local avoided = K.AVOIDED[action] == true
    if ns.InGroup() and own ~= true then return true end
    local s = state.strikes
    if not (s and s.swing == swing) then
        s = { swing = swing, target = state.target, n = 0, hits = {}, blocked = state.strikeBlocked == swing,
              firstAt = now }
        state.strikes = s
        ns.After(swing + K.PROC_LAG + K.FRAME_LATER - now, function() StrikesEnd(s) end)
    end
    if s.n >= K.STRIKES_MAX then
        s.over = true   -- more than the weapon strikes: not the pair alone (StrikesEnd)
        return true
    end
    s.n, s.lastAt = s.n + 1, now
    -- The player's own lines are taken and none came right before it: someone else's.
    if avoided then
        -- A miss has no own line in this filter. It identifies neither attacker nor spell;
        -- keep positively paired hits, but do not invent a reason from an unrelated dodge.
        if own == true then s.missed = s.missed or action end
    else
        if own == false or (own == nil and not ns.DEV) then s.foreign = true end
        if own ~= true then s.unowned = true end
        s.hits[#s.hits + 1] = { amount = amount, crit = crit }
    end
    return true
end

-- isMain: the swing is a main hand swing. Returns true for an extra swing (Windfury's).
function D.OnSwing(now, duration, isMain, classOnly)
    if check.active then check.swings = check.swings + 1 end
    if ns.DEV then ns.count.swing = ns.count.swing + 1 end
    local prevAt = state.swingAt -- the swing before, for a single seal hit's card (SingleSeal)
    state.swingAt = now
    state.swingMain = isMain
    state.swingTarget = state.target
    local last = state.mainAt
    local totemSwing = not classOnly and Totem.Swing(now, isMain)
    local extra = isMain and last and now - last <= K.EXTRA_GAP and (state.mainDuration or 0) >= K.EXTRA_MIN or false
    if totemSwing == "root" then extra = false
    elseif totemSwing == "extra" then extra = true end -- an observed swing, never a synthetic one
    -- Without the Windfury window (a paladin's), the record's swings come from here, told apart
    -- as the swing itself tells them (not by the record's last entry).
    if isMain and not ns.winOn and check.active then
        if extra then RecNote(now, "XS") else wfRec.Swing(now); RecNote(now, "SW") end
    end
    state.swingRecord = { at = now, prevAt = prevAt, target = state.target, seal = state.seal, extra = extra,
        totemCd = state.sealTotemAt == now and now or nil, totemMiss = state.totemMissAt == now or nil,
        sealBefore = state.sealBefore, sealAt = state.sealAt,
        initialBefore = state.sealBefore, initialSealAt = state.sealAt,
        anchor = not classOnly and ns.CaptureMessageAnchor and ns.CaptureMessageAnchor() }
    if classOnly then
        -- Keep the extra-swing guard for Overpower and the seal owner for
        -- matching Echoes. No proc triggers, line requests or damage work.
        if isMain then state.mainAt, state.mainDuration = now, duration end
        if ns.sealClass then Attack(now) end
        return extra
    end
    if extra then
        -- Negative ambiguity lasts until this group's fixed publication
        -- deadline, beyond the positive callback-to-swing association window.
        for _, pending in ipairs(state.sealPending) do
            local proc = pending.proc
            if proc and pending.target == state.target and pending.record ~= state.swingRecord
                and now >= proc then
                pending.procContested = pending.procContested or {}
                pending.procContested[#pending.procContested + 1] = {at=proc, record=state.swingRecord, extra=true}
            end
        end
    end
    -- Cast callbacks can precede the swing in its very frame. Keep their
    -- still unresolved effects on this new record, regardless of event order.
    local casts = state.pendingHolyCasts
    for i = #casts, 1, -1 do
        local cast = casts[i]
        if not PendingHoly(cast, now) then table.remove(casts, i)
        -- A projectile can outlast selection of its cast target. A result
        -- observed on the new target does not settle the original cast.
        elseif now >= cast.at and (cast.area or cast.projectile or cast.targetUncertain or cast.target == state.target)
            and not HolyResolved(cast, state.target) then
            local projectileSettled = cast.projectile and not cast.area and cast.lineAt and cast.ucAt
                and cast.ucAt < now
                and (not ns.InGroup() or now - cast.lineAt >= 0.20 or (cast.namedLine and now - cast.lineAt >= 0.16))
            if projectileSettled or PriorInstantResult(cast, now, casts, prevAt) then
                ResolveHoly(cast, state.target)
            else
                local record = state.swingRecord
                record.preCasts = record.preCasts or {}
                record.preCasts[#record.preCasts + 1] = cast
            end
        end
    end
    state.swingRecord.preCastOverflow = (state.projectileOverflow
        and now <= state.projectileOverflow) or (state.castOverflowAt
        and now - state.castOverflowAt <= K.HIT_LAG_SURE) or nil
    Consecration.BeforeSwing(now, state.swingRecord)
    local hand = isMain and 0 or 1
    local previous = state.hands[hand]
    -- The swing's anchor: a proc whose callback comes after the target was lost is shown there.
    local record = { at = now, target = state.target, hand = hand, anchor = state.swingRecord.anchor }
    state.hands[hand] = record
    local chain = isMain and ChainSwing(now, record, previous)
    if not isMain and state.chainDisplay and state.chainDisplay.extraAt == now then state.chainDisplay.bad = true end
    local pending = state.pending
    Expire(now)
    pending[#pending + 1] = now
    if ns.sealClass then
        CommandProc(now)
        Attack(now)
    end
    Trigger(now)
    if extra then
        if ns.DEV then ns.count.extraSwing = ns.count.extraSwing + 1 end
        ExtraAttack(last, 1, "SX")
        if ns.WindfuryLikely() and not totemSwing and not chain then ExtraSwing(now) end
        extra = true
        if check.active then check.extras = check.extras + 1 end
        if previous and not totemSwing and not chain then record.root = previous.root or previous end
    end
    if isMain then
        state.mainAt, state.mainDuration = now, duration
        if not extra then
            state.mainTriggerAt = now
            if not ns.wfAmounts then Totem.RecordTrigger(now, state.target) end
        elseif not ns.wfAmounts and win.token and win.token.extraAnnounced then
            -- An announced non-Windfury extra swing (Thrash Blade, HoJ, Weaponmaster, Reckoning)
            -- is an independent melee trigger that can itself proc Windfury Totem.
            Totem.RecordTrigger(now, state.target)
        end
    end
    -- Windfury's cooldown event came first in this frame: its swing is here now.
    if isMain and state.cdWait == now then
        state.cdWait = nil
        CooldownSign(now, state.cdWaitId)
    end
    if isMain then WeaponWait(now) end
    if ns.sealClass and isMain and ns.Ledger then ns.Ledger.Swing(now, state.swingRecord, state.seal) end
    return extra
end

-- What the player's own lines tell of the swing at now: it landed (its line came right after
-- it), or it did not (none came in its frame). Known at once, in a group too, where the swing's
-- own result cannot be told from anyone's; the result that comes with the animation then changes
-- nothing. A swing that did not land stored nothing and set nothing off.
function D.OnSwingLanded(now, landed)
    local record = state.swingRecord
    -- The missing-line callback is not negative evidence against an own
    -- result or Echo already observed for this exact swing. Restoring that
    -- inventory would let a later swing discharge the same copies again.
    if not landed and record and record.at == now and record.copyLanded then return end
    -- An uncounted extra owns no copy to remove. Its timestamp may equal a
    -- root whose copy was proven by an Echo rather than a white damage line.
    if not landed and record and record.at == now and record.extra and not record.counted then return end
    local release = state.release
    if release and release.at ~= now then release = nil end
    if not landed and release and release.record and release.record.copyLanded then return end
    if landed then
        state.landed[now] = true
        if not ns.wfAmounts and ns.wfLinesOn then Totem.AddStamp(state.target, "whiteLandedAts", now) end
        if release then
            release.landed = true
            if release.sure and not state.claimedCopies[release.seal] then state.claimedCopies[release.seal] = true; state.claimedSnap = nil end
        end
        ConfirmCopy(now)
        return
    end
    -- Hits came of it all the same: its line went unseen. Left to what is told without the lines.
    if release and release.used then return end
    state.landed[now] = false
    ns.Trace("NOHIT")
    if ns.OnSwingMissed then ns.OnSwingMissed(now) end
    local stack = state.stack
    if release then
        release.used = true
        state.release = nil
        if stack.seal == release.by and stack.times[1] == now then
            stack.seal, stack.times, stack.at = release.seal, release.times, release.stackAt
            if release.record then release.record.counted = false end
        end
    else
        local times = stack.times
        for i = #times, 1, -1 do
            if times[i] == now then RemoveCopy(times, i); stack.at = times[#times] or 0 end
        end
        if record and record.at == now then record.counted = false end
    end
    NotifyCopies()
end

-- Only Events' adjacent swing-line / kill-line pair calls this. It proves the
-- white swing killed; a spell's line or a mere target change does not.
function D.OnSwingKilled(now)
    local record = state.swingRecord
    if record and record.at == now and record.target == state.target then record.killingSwing = true end
    local release = state.release
    if release and not release.used and release.at == now and release.target == state.target then
        release.killingSwing = true
        if release.record and release.record.echo == release.by.echo then release.echo = true end
    end
end

-- Whether a main hand swing came in this moment or just before it (PROC_LAG): a proc of the
-- weapon's comes with one, putting the imbue on does not (Events.lua, WindfuryCast).
function D.MainSwingNear(now)
    local swing = state.mainAt
    return swing ~= nil and now - swing >= 0 and now - swing <= K.PROC_LAG
end

-- Windfury's proc as the spell the player casts for it: the message, whatever the combat text is
-- set to. The extra attacks themselves still come by their swings, for their count and amount.
function D.OnWindfuryCast(now, id, weapon)
    if weapon or K.WEAPON_CD[id] then
        -- Events has already distinguished an actual proc cast from putting
        -- an imbue on. A known proc cast is its own anchor, even without a
        -- nearby white trigger; it cannot identify an amount in that case.
        local record = WeaponRecord()
        if not record or record.target ~= state.target or now-record.at < 0 or now-record.at > K.PROC_LAG then
            record = { at=now, target=state.target, named=true }
        end
        ConfirmWeapon(now, record, { at=now, fresh=true, event=true, target=state.target, owner=state })
        return
    end
    local count = ns.DEV and ns.count.extraSpell or 0
    if id then D.OnWindfuryCooldown(now, false, true, id) end
    if ns.DEV then ns.count.extraSpell = count + 1 end
    Windfury(now, "spell")
end

-- Windfury's proc as SPELL_UPDATE_COOLDOWN names it (Events.lua; in a fight only): a sign only with
-- a main hand swing in its frame or just before it, one per swing. The same event comes again as
-- the cooldown ends, CD_END on, and then it is no proc, though a swing may happen to be near.
-- old: the client says no cooldown began now (Events.lua): one running since earlier, or its end.
-- fresh: the client says one began just now. Then it is no end, however long after the last it
-- comes: the guess by its time is only for a client that does not tell.
-- totem: Events.lua found it Windfury Totem's proc by its name, of whatever rank (TotemProc).
-- Windfury Totem at a shaman's Stormstrike: no white swing roots it (CooldownSign looks for
-- one), so the proc went without a card (measured: 6 totem events, 4 cards).
-- The Stormstrike's own record takes it; its lines go to ShamanTotem like a swing's.
ShamanStormTotem = function(now)
    local batch = state.weaponBatch
    if not (ns.wfAmounts and batch and batch.owner == state and batch.target == state.target) then return false end
    local record = batch.record
    local lag = now - record.at
    if not record.storm or record.totemWf or lag < 0 or lag > WindowTail() then return false end
    -- A white swing in this frame or after it roots the proc as before.
    local latest = state.hands[0]
    if latest and latest.at >= record.at then return false end
    Windfury(now, "cd", nil, nil, nil, "totem", record)
    if not state.wf then return false end
    state.wf.family = "totem"
    record.totemWf = state.wf
    RecNote(now, "=totem:storm")
    return true
end

-- Windfury Totem's proc with no white swing of the player's in its moment: off an instant attack or a
-- spell (a paladin's log: 28 of 93 totem attacks came off Holy Strike or Judgement, 20 to
-- 51 ms after the cast; a callback counted only with a swing gives them no card and no sound).
-- The callback alone tells the proc: in the recordings all 43 totem callbacks
-- came at a proc and none as a cooldown ended. (InterHUD by inter2 alerts on that callback alone, with
-- no swing asked for: the idea is taken from there, none of its code.) The amount as at a swing
-- (WindowEnd): exactly one spell line of the player's with a physical hit on the target, in the
-- callback's frame or just after it, not an own cast's own line. Any class but the shaman, whose
-- totem lines go by ShamanTotem.
K.LOOSE_TAIL = K.TYPED_TAIL

-- Shaman Windfury Totem uses ShamanTotem (ns.wfAmounts = true): settle its opaque line at
-- HIT_LAG_SURE so a late named miss can still replace it, or immediately when named/away.
local function ShamanTotemAmount(at, wf, line, text, proof, rule, killed, away, hitAt)
    local owner, target = state, state.target
    local function publish(moved)
        if owner.finishTotem == publish then owner.finishTotem = nil end
        wf.shamanPending = nil
        if state ~= owner or state.target ~= target or wf.payload.lines
            or not ns.wfLinesOn or (proof and not ns.LogProofValid(proof)) then return end
        if state.totemMissAt and state.totemMissAt >= at - K.SAME_FRAME then
            wf.totemResolved = true
            wf.payload.reason, wf.payload.again, wf.payload.away = state.totemMissReason, true, moved or away or wf.payload.away
            if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, wf.at, state.totemMissAt, wf.cdAt) end
            EmitWindfury(wf.payload)
            return
        end
        wf.totemResolved = true
        wf.payload.lines, wf.payload.again, wf.payload.count, wf.payload.reason = {text}, true, nil, nil
        wf.payload.killed, wf.payload.away = killed, moved or away or wf.payload.away
        if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, wf.at, hitAt or at, wf.cdAt) end
        EmitWindfury(wf.payload)
        Decide("WFL", rule, "shown", 1)
    end
    if line == "totem" or away then publish(); return end
    wf.shamanPending = true
    owner.finishTotem = publish
    ns.After(math.max(0, at + K.HIT_LAG_SURE - ns.Now()), function()
        if owner.finishTotem == publish then publish() end
    end)
end

local function RemoveTotemWaiter(waiter)
    local waiters = state.totemWaiters
    if not waiters then return end
    for i = #waiters, 1, -1 do
        if waiters[i] == waiter then table.remove(waiters, i); return end
    end
end

-- WindfuryLedger.lua: the line of the frame that named the totem. line: its text and, on the target, its own
-- result; without a line the attack was avoided (event: its typed miss). It outranks every later guess, and a
-- proc Detect did not take for a new one (two within WF_REPEAT) gets a card of its own.
function D.TotemNamed(at, line, lineAt)
    local event = line and line.miss
    if event then line = nil end
    local wf
    for _, w in ipairs(state.totemWaiters or {}) do if w.wf.cdAt == at then wf = w.wf; RemoveTotemWaiter(w); break end end
    for _, r in ipairs(state.recentWf or {}) do if not wf and r.family == "totem" and (r.cdAt or r.at) == at then wf = r end end
    if wf and (wf.totemResolved or wf.payload.lines) then return end
    for _, e in ipairs(state.weaponBatch and state.weaponBatch.lines or {}) do if e.at == lineAt then e.used = true end end
    -- Whatever else that frame held is explained as well: no other proc may take one of its lines.
    for _, e in ipairs(state.physLines or {}) do if e.at == lineAt then e.used, e.excluded = true, true end end
    if not wf then
        local anchor = line and line.unit and ns.CaptureMessageAnchor and ns.CaptureMessageAnchor(line.unit)
        if anchor then state.wfAnchor = { anchor = anchor } end
        local made = Windfury(at, "cd", nil, nil, nil, "totem", { named = at })
        state.wfAnchor = nil
        if not made then return end
        wf = state.wf
        wf.cdAt = at
        state.lastTotemProcAt, state.lastTotemProcTarget = at, state.target
    end
    wf.totemResolved, wf.totemClosed, wf.inferredWhite = true, true, nil
    local p = wf.payload
    p.reason = not line and (K.SPELL_MISS_REASON[event] or "avoided") or nil
    p.lines = line and { line.text } or nil
    p.hits = p.reason and nil or p.hits
    p.fallbackHit, p.killed, p._checkWhy = line and line.hit or nil, line and line.killed or nil, nil
    p.count, p.again = nil, true
    if wf.target ~= state.target then p.away = true end
    if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, wf.at, at, at) end
    EmitWindfury(p)
    Decide("WFL", "totem-ledger", "shown", line and 1 or 0)
end

-- The same for a shaman's weapon: its one or two strikes in the frame that named 439440.
function D.WeaponNamed(at, list, lineAt)
    local wf
    -- Whether the callback was a proc is Detect's own question (its end, an inactive flag, the weapon's own
    -- 1.5 s): only a proc confirmed there gets its lines here, never a card of its own.
    for _, r in ipairs(state.recentWf or {}) do if r.family == "weapon" and math.abs(r.at - at) <= K.PROC_LAG then wf = r end end
    if not wf or wf.payload.lines or #wf.payload.hits > 0 then return end
    for _, e in ipairs(state.weaponBatch and state.weaponBatch.lines or {}) do if e.at == lineAt then e.used = true end end
    local p, lines, miss, lineCrits = wf.payload, {}, nil, nil
    local killed = false
    for i = 1, #list do
        local entry = list[i]
        if entry.miss then
            miss = entry.miss
        else
            lines[#lines + 1], killed = entry.text, killed or entry.killed
            -- Keep the flag on its own line even when a missed strike was skipped.
            if entry.hit and entry.hit.crit then
                lineCrits = lineCrits or {}
                lineCrits[#lines] = true
            end
        end
    end
    if #lines == 0 then
        p.reason, p.again = K.SPELL_MISS_REASON[miss] or "avoided", true
        EmitWindfury(p)
        return
    end
    p.lines, p.named, p.again, p.reason, p.killed, p._checkWhy = lines, true, true, nil, killed or nil, nil
    p.lineCrits = lineCrits
    p.count = #lines > 1 and #lines or nil
    if wf.target ~= state.target then p.away = true end
    if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, wf.at, at, at) end
    EmitWindfury(p)
    Decide("WFL", "weapon-ledger", "shown", #lines)
end

function Totem.HasActiveWaiter(target)
    local waiters = state.totemWaiters
    if not waiters then return false end
    for _, w in ipairs(waiters) do
        if w.target == target and not w.wf.totemResolved then return true end
    end
    return false
end

function Totem.AddStamp(target, field, now)
    if not target then return end
    local list = target[field]
    if not list then list = {}; target[field] = list end
    while list[1] and now - list[1] > 1.5 do table.remove(list, 1) end
    list[#list + 1] = now
end

function Totem.HasStamp(target, field, at, window)
    local list = target and target[field]
    if not list then return false end
    local tol = window or 0
    for i = 1, #list do
        local ts = list[i]
        if ts >= at and ts - at <= tol then return true end
    end
    return false
end

function Totem.HasStampBefore(target, field, at, window, beforeAt)
    local list = target and target[field]
    if not list then return false end
    local tol = window or 0
    for i = 1, #list do
        local ts = list[i]
        if ts >= at and ts - at <= tol and ts < beforeAt then return true end
    end
    return false
end

function Totem.UnknownMissCount(target, at)
    local count = 0
    for _, e in ipairs(state.physLines or {}) do
        if e.target == target and e.kind == "unknown miss" and e.at == at then count = count + 1 end
    end
    return count
end

function Totem.RecordTrigger(now, target, spellID)
    local list = state.totemTriggers
    if not list then list = {}; state.totemTriggers = list end
    local pool = state.trigPool
    if not pool then pool = {}; state.trigPool = pool end
    while list[1] and now - list[1].at > 1.5 do
        local old = table.remove(list, 1)
        if #pool < 16 then old.target = nil; pool[#pool + 1] = old end
    end
    local entry
    if #pool > 0 then
        entry = pool[#pool]; pool[#pool] = nil
        entry.at, entry.target, entry.spellID = now, target, spellID
    else
        entry = { at = now, target = target, spellID = spellID }
    end
    list[#list + 1] = entry
end

function Totem.NextTrigger(target, afterAt, limitAt)
    local latest
    for _, tr in ipairs(state.totemTriggers or {}) do
        if tr.target == target and tr.at > afterAt + K.SAME_FRAME
            and (not limitAt or tr.at <= limitAt) then
            latest = tr.at
        end
    end
    return latest
end

function Totem.HasNewTrigger(sinceAt, target)
    if not sinceAt or not target then return false end
    for _, tr in ipairs(state.totemTriggers or {}) do
        if tr.target == target and tr.at > sinceAt then return true end
    end
    return false
end

local TryResolveWaiter

function Totem.DeferredUntil(wf)
    if not wf or wf.totemClosed then return nil end
    local now = ns.Now()
    for _, w in ipairs(state.totemWaiters or {}) do
        if w.wf == wf then
            if w.deferredTo and now + 1e-6 < w.deferredTo then return w.deferredTo end
            local endAt = math.max(w.at + K.HIT_LAG_SURE, w.at + w.tail)
            if not wf.totemResolved and now + 1e-6 >= endAt then
                TryResolveWaiter(w, true)
                if w.deferredTo and now + 1e-6 < w.deferredTo then return w.deferredTo end
            end
        end
    end
end

function Totem.CapWaiters(target, boundAt, excludeWf)
    local waiters = state.totemWaiters
    if not waiters then return end
    local cap = boundAt - K.SAME_FRAME
    for _, w in ipairs(waiters) do
        if w.target == target and w.wf ~= excludeWf and not w.wf.totemResolved then
            if not w.maxAt or cap < w.maxAt then
                w.maxAt = cap
                local endAt = math.max(w.at + K.HIT_LAG_SURE, w.at + w.tail)
                if w.deferredTo or ns.Now() + 1e-6 >= endAt then
                    local waiter = w
                    ns.After(0, function()
                        local due = math.max(waiter.at + K.HIT_LAG_SURE, waiter.at + waiter.tail)
                        if ns.Now() + 1e-6 >= due then TryResolveWaiter(waiter, true) end
                    end)
                end
            end
        end
    end
end

function Totem.MarkAway(target, now)
    local killed = target and (target.deathAt
        or (target.killedAt and now and now >= target.killedAt and now - target.killedAt <= 0.05))
    if target and now and not target.awayAt and not killed then target.awayAt = now end
    local waiters = state.totemWaiters
    if not waiters then return end
    for _, w in ipairs(waiters) do
        if w.target == target and not w.wf.totemResolved then
            w.away = true
            -- After a switch we cannot infer a match from subsequent target events.
            -- Only a named line or a pair already complete before the switch can stand.
            local freeEnd = math.min(w.at + w.tail, (w.wf.at or w.at) + 0.15)
            if now and not killed and now < freeEnd then w.namedOnly, w.lostEarly = true, true end
        end
    end
end

function Totem.Notify(target)
    local waiters = state.totemWaiters
    if not waiters or #waiters == 0 then return end
    local i = 1
    while i <= #waiters do
        local w = waiters[i]
        if w.target == target then TryResolveWaiter(w, false) end
        if waiters[i] == w then i = i + 1 end
    end
end

-- Entries are short-lived and belong to the target generation that received them.
-- Keep named results independently of UNIT_COMBAT: the client may hide its school.
function Totem.Entry(now, kind, text, verified, reason, targetOverride, anchorOverride)
    local entries = state.physLines
    if not entries then entries = {}; state.physLines = entries end
    while entries[1] and now - entries[1].at > 1.5 do table.remove(entries, 1) end
    local target = targetOverride or state.target
    local anchor = anchorOverride or (target == state.target and ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()) or nil
    local entry = { at = now, target = target, anchor = anchor, kind = kind, text = text, verified = verified, reason = reason }
    entries[#entries + 1] = entry
    if (kind == "totem" or kind == "miss") and verified then Totem.Notify(target) end
    return entry
end

function Totem.TriggerLanded(name, startAt, resultAt)
    for _, frame in ipairs(state.nameFrames or {}) do
        if frame.at >= startAt and frame.at < resultAt and Totem.NamedTriggerHit(frame, name) then return true end
    end
    return false
end

function Totem.HasLandedTrigger(target, startAt, hitAt)
    if Totem.HasStamp(target, "whiteLandedAts", startAt, 0) then return true end
    if Totem.HasStampBefore(target, "castLandedAts", startAt, K.SAME_FRAME, hitAt) then return true end
    if not ns.sealClass then return false end
    for _, trigger in ipairs(state.totemTriggers or {}) do
        if trigger.target == target and trigger.at == startAt and trigger.spellID then
            local name = trigger.spellID == 20271 and "J" or (ns.HolyNamed and ns.HolyNamed(trigger.spellID))
            if name and Totem.TriggerLanded(name, startAt, hitAt) then return true end
        end
    end
    return false
end

-- A protected line proves the player's own spell missed, but has no usable spell or
-- target link. A single landed trigger and a Totem callback in the proc window can
-- account for the sole adjacent target miss. Keep competing direct casts and unresolved
-- Command procs separate; their misses use these same colors.
function Totem.PairedMiss(w, e)
    if not w.proof or (w.proof.foreign and e.reason ~= "avoided") or not e.verified
        or w.target ~= state.target then return false end
    local wfAt = w.wf.at or w.at
    local lo, hi = wfAt - K.SAME_FRAME, w.at + w.tail
    if e.at < lo or e.at > hi then return false end
    if not Totem.HasStamp(w.target, "totemCdAts", lo, math.max(0, hi - lo)) then return false end
    local results = 0
    for _, at in ipairs(w.target.avoidAts or {}) do
        if at == e.at then results = results + 1 end
    end
    if results ~= 1 then return false end
    if Totem.HasStamp(w.target, "cmdProcAts", e.at, 0)
        or Totem.HasStamp(w.target, "cmdCdAts", e.at, 0) then return false end
    local first = w.at - K.PROC_LAG
    local function UnresolvedCmd(field)
        for _, ts in ipairs(w.target[field] or {}) do
            if ts >= w.at and ts < e.at then
                local resolved = false
                for _, hAt in ipairs(w.target.holyHitAts or {}) do
                    if hAt >= ts and hAt < e.at then resolved = true; break end
                end
                if not resolved then return true end
            end
        end
        return false
    end
    if UnresolvedCmd("cmdProcAts") or UnresolvedCmd("cmdCdAts")
        or (state.procCastAt and state.procCastAt >= first and state.procCastAt <= e.at) then return false end
    local root
    for _, trigger in ipairs(state.totemTriggers or {}) do
        if trigger.target == w.target and trigger.at >= w.at and trigger.at <= e.at then
            if root or trigger.at ~= w.at then return false end
            root = trigger
        end
    end
    if not root then return false end
    if state.castLineAt and state.castLineAt >= first and state.castLineAt <= e.at
        and (not root.spellID or state.castLineAt ~= root.at) then return false end
    local casts = 0
    for _, at in ipairs(w.target.attackCastAts or {}) do
        if at >= first and at <= e.at then
            if not root.spellID or at ~= root.at or casts > 0 then return false end
            casts = casts + 1
        end
    end
    for _, cast in ipairs(state.pendingHolyCasts) do
        if cast.projectile and cast.at <= e.at and e.at - cast.at <= cast.projectile + K.PROC_LAG then
            return false
        end
    end
    local whiteLanded = Totem.HasStamp(w.target, "whiteLandedAts", w.at, 0)
    if not root.spellID then return whiteLanded end
    if not ns.sealClass then
        return Totem.HasStampBefore(w.target, "castLandedAts", w.at, K.SAME_FRAME, e.at)
    end
    local name = root.spellID == 20271 and "J" or (ns.HolyNamed and ns.HolyNamed(root.spellID))
    if not name or whiteLanded then return false end
    return Totem.TriggerLanded(name, w.at, e.at)
end

-- One physical result and its line, with no loose damage. Known Holy
-- seal hits and one independently paired Touch of the Grave may share it.
function Totem.ClosedPhysical(target, at)
    for _, f in ipairs(state.nameFrames or {}) do
        if f.at == at then
            local shadows = f.pairedShadow or 0
            if shadows > 1 or (shadows == 1 and not Totem.HasStamp(target, "touchCdAts", at, 0))
                or f.changedTarget or f.missed or f.lines ~= f.hits + 1 + shadows then return end
            if (f.hits == 0 and #f.names == 0)
                or (f.hits == f.covered and f.sealNamedHits == f.hits and not f.has.T) then return f end
            return
        end
    end
end

-- At an early target change the tail cannot supply target results any more.
-- Keep a *completed* old-target pair only: a previously landed trigger,
-- exactly one observed physical spell on that target in the Totem CD frame,
-- and every other line of that frame accounted for by its named Holy hits.
-- A later named result still wins. The card keeps its original anchor.
function Totem.CompleteBeforeSwitch(w, hit)
    if not w.lostEarly or w.explicitNamedOnly or not ns.sealClass or not ns.spellMissLines
        or not w.proof or w.proof.foreign or not hit.verified or not hit.ucHit or not hit.text
        or not w.target.awayAt or w.target.awayAt <= hit.at or w.target.deathAt
        or hit.at <= w.at or hit.at ~= (w.wf.cdAt or w.wf.at)
        or not Totem.HasStamp(w.target, "totemCdAts", hit.at, 0) then return false end
    -- A live switch after Judgement is ambiguous. Its killing blow has a
    -- separate, stricter path below. Require a landed white or melee strike.
    local landed = Totem.HasStamp(w.target, "whiteLandedAts", w.at, 0)
    for _, trigger in ipairs(state.totemTriggers or {}) do
        if trigger.target == w.target and trigger.at == w.at and trigger.spellID then
            if trigger.spellID == 20271 then return false end
            local name = ns.HolyNamed(trigger.spellID)
            if name and Totem.TriggerLanded(name, w.at, hit.at) then landed = true end
        end
    end
    if not landed then return false end
    return Totem.ClosedPhysical(w.target, hit.at) ~= nil
end

-- A competing spell is never proof of a Totem by itself. Retain the
-- callback on the current target, including when it precedes the cast.
function D.OnTouchCooldown(now)
    Totem.AddStamp(state.target, "touchCdAts", now)
end
function D.OnGroundCooldown(now, rank)
    state.target.groundCdAt, state.target.groundCdRank = now, rank
end

-- One own Holy result after a Command dodge must be fully accounted for.
-- It can share the physical frame, or land just after a
-- confirmed seal switch in that frame. An isolated shield
-- reflection is a different log family, never a second spell credit.
function Totem.SealBesideDodge(target, hitAt, missAt)
    local holyAt
    for _, at in ipairs(target.holyHitAts or {}) do
        if at >= missAt and at - missAt <= K.BURST_GAP then
            if holyAt or at < hitAt then return false end
            holyAt = at
        end
    end
    if not holyAt then return false end
    if holyAt == hitAt then
        local result = Totem.ClosedPhysical(target, hitAt)
        return result and result.hits == 1 and result.has.R and #result.names == 1
    end
    if state.sealCastAt ~= hitAt or not state.seal or not state.seal.always then return false end
    local paired, seal
    for _, frame in ipairs(state.nameFrames or {}) do
        if frame.at == hitAt then paired = frame end
        if frame.at == holyAt then seal = frame end
    end
    -- Spellbook ranks suppress their own cast callback as a hit. The
    -- separate, named result is required whether that callback survived or not.
    return paired and not paired.changedTarget and not paired.missed
        and paired.hits == 0 and paired.lines == 1
        and (#paired.names == 0 or (#paired.names == 1 and paired.has.R))
        and seal and seal.lines == 1 and seal.sealNamedHits == 1 and IndependentHolyFrame(seal, "R", missAt)
end

-- Seen in recordings. Two separate frames:
-- one isolated miss with its own callback, one verified physical result
-- in the Totem callback frame. A different seal can land after the dodge.
function Totem.SeparateMiss(w, hit, miss)
    if not ns.sealClass or not ns.spellMissLines or not w.proof or w.proof.foreign
        or w.target ~= state.target or not hit.verified or not hit.ucHit or not miss.verified
        or hit.at ~= (w.wf.cdAt or w.wf.at) or hit.at == miss.at
        or Totem.UnknownMissCount(w.target, miss.at) ~= 1
        or Totem.HasStamp(w.target, "totemCdAts", miss.at, 0) then return false end
    local touch = Totem.HasStamp(w.target, "touchCdAts", miss.at, 0)
    local command = Totem.HasStamp(w.target, "cmdProcAts", miss.at, 0)
    -- The initial application itself can miss.
    -- Its exact cast rank + matching callback follow the landed Totem.
    -- An old ground, an early cooldown or a tick cannot prove that miss.
    local ground = miss.at > hit.at and state.consCastAt == miss.at
        and w.target.groundCdAt == miss.at and w.target.groundRank == w.target.groundCdRank
    for _, f in ipairs(state.nameFrames or {}) do
        if f.at == miss.at and f.missCount == 1 and not f.changedTarget
            and f.hits == 0 and f.lines == 0 and not f.missNames then
            if touch ~= ground and not command and miss.reason == "MISS" then
                return #f.names == 0
            end
            -- A Command cast can share Touch's miss and get a second
            -- callback with its own landed Holy result in the Totem frame.
            if touch and command and not ground and miss.at < hit.at and miss.reason == "MISS"
                and f.has.C and #f.names == 1 and Totem.HasStamp(w.target, "cmdCdAts", miss.at, 0)
                and Totem.HasStamp(w.target, "cmdCdAts", hit.at, 0) then
                local result = Totem.ClosedPhysical(w.target, hit.at)
                return result and not result.pairedShadow and result.hits == 1 and result.has.C and #result.names == 1
            end
            -- An unexplained Holy result could be the landed Command and
            -- the dodge the Totem (seen in DM Tribute).
            if command and not touch and miss.at < hit.at and miss.reason == "DODGE"
                and f.has.C and #f.names == 1 and Totem.HasStamp(w.target, "cmdCdAts", miss.at, 0)
                and not Totem.HasStamp(w.target, "cmdCdAts", hit.at, 0) then
                return Totem.SealBesideDodge(w.target, hit.at, miss.at)
            end
            return false
        end
    end
    return false
end

-- One physical SPELL_DAMAGE at 10610 and a distinct Paladin spell miss.
-- A missed Holy Strike can follow the proc (seen in UBRS). Consecration
-- can miss in its own tick frame even alongside a successful Totem proc.
function Totem.OtherSpellMiss(w, hit, miss)
    if not ns.sealClass or not ns.spellMissLines or not w.proof or w.proof.foreign
        or w.target ~= state.target or not hit.verified or not hit.ucHit or miss.verified == false
        or hit.at ~= (w.wf.cdAt or w.wf.at) or miss.at < hit.at
        or Totem.UnknownMissCount(w.target, miss.at) ~= 1
        or Totem.HasStamp(w.target, "cmdProcAts", miss.at, 0)
        or Totem.HasStamp(w.target, "cmdCdAts", miss.at, 0)
        or state.procCastAt == miss.at then return false end
    for _, f in ipairs(state.nameFrames or {}) do
        if f.at == miss.at and f.missCount == 1 and not f.changedTarget
            and f.hits == 0 and #f.names == 1 then
            if f.has.T then
                if miss.reason ~= "MISS" or not Consecration.Active(f.at)
                    or f.lines ~= (miss.at == hit.at and 1 or 0) then return false end
                if miss.verified then return true end
                -- An off-target tick has no UNIT_COMBAT for the current target.
                -- Require a separate, complete physical frame and a second
                -- tick callback with the ground pulse's actual target hit.
                if miss.at <= hit.at or Totem.HasStamp(w.target, "totemCdAts", miss.at, 0)
                    or not Totem.ClosedPhysical(w.target, hit.at) then return false end
                for _, other in ipairs(state.nameFrames) do
                    if other.at > f.at and other.at - f.at <= K.SAME_FRAME and other.has.T
                        and not other.changedTarget and not other.missed and other.hits == 1
                        and other.covered == 1 and other.lines == 1 and not other.sealNamedHits then return true end
                end
                return false
            end
            if not miss.verified then return false end
            if f.lines ~= 0 or f.at <= hit.at or Totem.HasStamp(w.target, "totemCdAts", f.at, 0) then
                return false
            end
            for _, cast in ipairs(state.pendingHolyCasts) do
                if cast.melee and cast.name == f.names[1] and cast.frame == f
                    and cast.target == w.target and not cast.missCoverageLost then return true end
            end
        end
    end
    return false
end

-- Reckoning can deliver several white attacks alongside Totem.
-- Every extra must already have its own typed
-- swing result. Only the directly paired spell in the callback frame is
-- eligible. A later AoE batch can supply a free UNIT_COMBAT amount without
-- a paired line, but cannot turn a white hit into Totem damage.
function Totem.BesideExtraSwings(w, paired, count, batch)
    if not paired or not ns.sealClass or not ns.spellMissLines or w.target ~= state.target
        or w.away or w.lostEarly or w.target.deathAt or not w.proof or w.proof.foreign
        or not win.typed or win.overflow or win.typedExtraBad or win.offhand
        or win.at ~= w.at or not win.token or win.token.wf ~= w.wf
        or paired.at <= w.at or not Totem.HasStamp(w.target, "whiteLandedAts", w.at, 0)
        or not Totem.HasStamp(w.target, "totemCdAts", paired.at, 0) then return false end
    if count == 2 then
        if not batch or batch.at <= paired.at or not batch.hit or batch.text then return false end
    elseif count ~= 1 then return false end
    local swings = 0
    for i = 1, win.n do
        if win.kind[i] == "extra" then
            if win.event[i] ~= "SWING_DAMAGE" and win.event[i] ~= "SWING_MISSED" then return false end
            swings = swings + 1
        end
    end
    return swings == win.extras
end

TryResolveWaiter = function(w, final)
    local wf = w.wf
    if state ~= w.owner or win.epoch ~= w.epoch or wf.totemResolved then
        RemoveTotemWaiter(w)
        return false
    end
    if wf.payload.lines and not wf.inferredWhite then
        RemoveTotemWaiter(w)
        return false
    end
    if not (ns.wfLinesOn and ns.lineTyped) or (w.proof and not ns.LogProofValid(w.proof)) then
        if final then
            if not wf.payload.lines and not wf.payload.reason then CheckHold(wf.payload, "no safe line") end
            wf.inferredWhite, wf.totemClosed = nil, true
            RemoveTotemWaiter(w)
        end
        return false
    end
    local hi = math.max(w.at + K.HIT_LAG_SURE, w.at + w.tail)
    if w.maxAt and w.maxAt < hi then hi = w.maxAt end
    local freeHi = w.at + w.tail
    if w.maxAt and w.maxAt < freeHi then freeHi = w.maxAt end
    local named, free, names, candidates, veto, castAt, crossUncAt = nil, nil, 0, 0, false, nil, nil
    local miss, misses, cmdMisses = nil, 0, 0
    local paired, batch
    local function PureHolyFrame(at)
        if Totem.HasStamp(w.target, "totemCdAts", at, 0) then return false end
        for _, f in ipairs(state.nameFrames or {}) do
            if f.at == at then
                return f.lines == 1 and #f.names >= 1
            end
        end
        return false
    end
    local function HasCastVeto(targetAt)
        if not castAt then return false end
        for _, e in ipairs(state.physLines or {}) do
            if e.target == w.target and e.kind == "cast"
                and e.at >= w.at - K.SAME_FRAME and e.at <= hi then
                -- A trigger/prior cast (castAt <= w.at) that landed physically in its own cast
                -- frame (<= SAME_FRAME) strictly before this Windfury hit (e.at < targetAt) is
                -- the trigger itself, not a competing cast.
                local ownOrPrior = e.castAt and e.castAt <= w.at
                    and e.at - e.castAt <= K.SAME_FRAME and targetAt and e.at < targetAt
                if not ownOrPrior and (not targetAt or e.at <= targetAt + K.SAME_FRAME + 1e-6) then
                    return true
                end
            end
        end
        return false
    end
    for _, e in ipairs(state.physLines or {}) do
        if e.target == w.target and e.at >= w.at - K.SAME_FRAME and e.at <= hi then
            if e.kind == "totem" or e.kind == "miss" then
                if not e.used then names, named = names + 1, e end
            elseif e.kind == "free" then
                if not e.used and e.at <= freeHi and not PureHolyFrame(e.at) then
                    candidates = candidates + 1
                    free = e
                    if e.at == wf.cdAt and e.verified and e.ucHit and e.text then paired = e end
                    if e.hit and not e.text then batch = e end
                end
            elseif e.kind == "cast" then
                if not castAt or e.at < castAt then castAt = e.at end
            elseif e.kind == "uncertain hit" then
                if e.at <= freeHi then
                    if e.crossFrame then
                        if not crossUncAt or e.at < crossUncAt then crossUncAt = e.at end
                    else
                        veto = true
                    end
                end
            elseif e.kind == "unknown miss" and e.at <= freeHi then
                -- A Seal of Command proc cast (SC 20424) paired in the same frame with CD 20424
                -- and a single opaque miss, with no Holy hit in [at, at + BURST_GAP] and no
                -- same-frame totem CD, accounts positively for that miss in any event order.
                -- Stored Command copy misses also emit CD 20424 without SC 20424 (seen in LBRS).
                local hasCmdCd = Totem.HasStamp(w.target, "cmdCdAts", e.at, 0)
                local hasTotemCd = Totem.HasStamp(w.target, "totemCdAts", e.at, 0)
                local oneMiss = Totem.UnknownMissCount(w.target, e.at) == 1
                local commandMiss = hasCmdCd and not hasTotemCd and oneMiss
                    and ((Totem.HasStamp(w.target, "cmdProcAts", e.at, 0)
                            and not Totem.HasStamp(w.target, "holyHitAts", e.at, K.BURST_GAP))
                        or not Totem.HasStamp(w.target, "cmdProcAts", e.at, 0))
                -- An AoE melee trigger (e.g. Whirlwind/Cleave) that landed at w.at while another
                -- swing/target in the same frame was parried/dodged before the totem CD arrived
                -- is the trigger's own miss, not Windfury Totem's.
                local triggerAoeMiss = not ns.sealClass and e.at == w.at and not hasTotemCd
                    and Totem.HasStamp(w.target, "castLandedAts", e.at, 0)
                if not commandMiss and not triggerAoeMiss and not e.nonPhysMiss then
                    if hasCmdCd and hasTotemCd and oneMiss then cmdMisses = cmdMisses + 1 end
                    miss, misses = e, misses + 1
                end
            end
        end
    end
    local uncVeto = veto
    local withExtras = final and names == 0 and misses == 0 and not veto and not castAt and not crossUncAt
        and (win.extras or 0) > 0 and Totem.BesideExtraSwings(w, paired, candidates, batch)
    if withExtras then free, candidates = paired, 1 end
    if crossUncAt then
        if not (candidates == 1 and free and free.at < crossUncAt - K.SAME_FRAME) then
            veto = true
        end
    end
    -- A cast that arrived strictly after an already-landed free hit (or verified miss), or the
    -- trigger cast itself (castAt <= w.at) that landed strictly before the Windfury result,
    -- does not veto it; competing casts after w.at or within the same frame still veto.
    if castAt then
        if candidates == 1 and free then
            if HasCastVeto(free.at) then veto = true end
        elseif misses == 1 and miss then
            if HasCastVeto(miss.at) then veto = true end
        else
            veto = true
        end
    end
    -- If a verified physical hit landed in the exact frame of a stored Command copy miss + totem CD,
-- that single Command miss does not veto the landed Windfury Totem hit (seen in LBRS).
    if candidates == 1 and free and free.verified and misses == 1 and miss
        and ((cmdMisses == 1 and miss.at == free.at) or Totem.OtherSpellMiss(w, free, miss)
            or Totem.SeparateMiss(w, free, miss)) then
        misses, miss = 0, nil
    end
    local targetDead = w.target.deathAt and w.target.deathAt >= w.at and w.target.deathAt <= hi
    -- In UBRS: Judgement hit, followed by the only own physical spell result,
    -- the kill line and the totem callback before the dying target vanished.
    -- Bind that observed line while the old target still supplies its events.
    if w.loose and w.proof and not w.proof.foreign and w.target == state.target
        and ns.spellMissLines and not w.namedOnly and names == 0 and misses == 0 and not veto
        and candidates == 1 and free and free.verified and free.at == wf.at
        and w.target.ownKillLineAt == free.at and w.at < free.at then
        for _, trigger in ipairs(state.totemTriggers or {}) do
            if trigger.target == w.target and trigger.at == w.at and trigger.spellID == 20271
                and Totem.TriggerLanded("J", w.at, free.at) then w.killingHit = free; break end
        end
    end
    local pick
    if names == 1 and named.verified then
        -- If a newer Windfury-capable trigger landed before this named line, do not let the older
        -- waiter consume it until a callback for that newer trigger has had PROC_LAG to cap us.
        local nextTrig = Totem.NextTrigger(w.target, w.at, math.min(hi, named.at + K.SAME_FRAME))
        if nextTrig and named.at >= nextTrig - K.SAME_FRAME then
            if not final then return false end
            local deferUntil = nextTrig + K.PROC_LAG
            if ns.Now() + 1e-6 < deferUntil then
                if (w.deferredTo or 0) < deferUntil then
                    w.deferredTo = deferUntil
                    ns.After(math.max(0, deferUntil - ns.Now()), function()
                        if w.deferredTo == deferUntil then TryResolveWaiter(w, true) end
                    end)
                end
                return false
            end
        end
        pick = named
    elseif not wf.inferredWhite and not wf.payload.reason and names == 0 and final and not veto then
        local preAwayFreeOk = w.extraOwn and not w.explicitNamedOnly
            and candidates == 1 and free and free.verified and misses == 0
            and (not w.target.deathAt or free.at <= w.target.deathAt)
            and (not w.target.awayAt or free.at <= w.target.awayAt)
        local deadFreeOk = targetDead and not w.namedOnly
            and candidates == 1 and free and free.verified and misses == 0
            and (w.target.deathAt > free.at
                or (w.target.deathAt == free.at and w.target.ownKillLineAt == free.at
                    and Totem.HasLandedTrigger(w.target, w.at, free.at)))
        local settledBeforeSwitch = candidates == 1 and misses == 0 and Totem.CompleteBeforeSwitch(w, free)
        if (not w.namedOnly and not targetDead) or (free and free == w.killingHit) or preAwayFreeOk or deadFreeOk
            or settledBeforeSwitch or withExtras then
            if misses == 0 and candidates == 1 then pick = free
            elseif misses == 1 and candidates == 0 and Totem.PairedMiss(w, miss) then pick = miss end
        end
    end
    -- Off-target Windfury Totem proc (e.g. Whirlwind/Cleave hitting a secondary mob without
    -- UNIT_COMBAT "target"): a sole unexcluded free SPELL_DAMAGE line right in the narrow
    -- totem-CD window supplies the amount when spell-miss lines are active and no veto applies.
    if not pick and not wf.inferredWhite and not wf.payload.reason and final
        and names == 0 and candidates == 0 and misses == 0 and not targetDead
        and not w.namedOnly and not ns.sealClass and ns.spellMissLines and not uncVeto then
        local cdAt = wf.cdAt or wf.at
        local uLo = math.max(w.at - K.SAME_FRAME, cdAt - K.SAME_FRAME)
        local uHi = math.min(freeHi, cdAt + 0.06)
        local unpaired, uCount = nil, 0
        for _, e in ipairs(state.physLines or {}) do
            if e.target == w.target and e.kind == "unpaired" and not e.used and not e.excluded and e.text
                and e.at >= uLo and e.at <= uHi then
                uCount, unpaired = uCount + 1, e
            end
        end
        if uCount == 1 and not HasCastVeto(unpaired.at)
            and not (crossUncAt and crossUncAt <= unpaired.at + K.SAME_FRAME) then
            pick = unpaired
        end
    end
    local pendingWhite = win.token and win.token.wf == wf and win.token.whitePending == true
    if not pick and not wf.inferredWhite and not wf.payload.reason and not pendingWhite and final and targetDead
        and not veto and candidates <= 1 and names <= 1 and misses <= 1 then
        pick = { reason = "died" }
    end
    if not pick or pick.used then
        if final then
            if not wf.inferredWhite and not pendingWhite and not wf.payload.lines and not wf.payload.reason then
                local bucket, detail
                if veto then
                    bucket, detail = castAt and "cast" or "ambiguous", "veto"
                elseif w.namedOnly then
                    bucket, detail = (w.lostEarly or w.away) and "target lost" or "no safe line", "namedOnly"
                elseif candidates > 1 or names > 1 or misses > 1 then
                    bucket, detail = "ambiguous", "multi"
                else
                    bucket, detail = "no safe line", "no safe line"
                end
                CheckHold(wf.payload, bucket, detail)
            end
            wf.inferredWhite, wf.totemClosed = nil, true
            RemoveTotemWaiter(w)
        end
        return false
    end
    pick.used, wf.totemResolved, wf.totemClosed, wf.inferredWhite = true, true, true, nil
    RemoveTotemWaiter(w)
    if not pick.reason or pick.kind == "miss" or pick.kind == "unknown miss" then
        if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, wf.at, pick.at, wf.cdAt) end
    end
    if pick.reason then
        wf.payload.lines, wf.payload.reason, wf.payload.killed, wf.payload.fallbackHit = nil, pick.reason, nil, nil
    elseif pick.hit then
        wf.payload.lines, wf.payload.hits, wf.payload.reason, wf.payload.killed, wf.payload.fallbackHit = nil, { pick.hit }, nil, nil, nil
    else
        wf.payload.lines, wf.payload.reason, wf.payload.killed = {pick.text}, nil, nil
        wf.payload.fallbackHit = pick.ucHit and { amount = pick.ucHit.amount, crit = pick.ucHit.crit } or nil
    end
    wf.payload._checkWhy = nil
    wf.payload.count, wf.payload.again = nil, true
    wf.payload.away = w.away or (state.target ~= w.target) or wf.payload.away
    EmitWindfury(wf.payload)
    Decide("WFL", pick.hit and "totem-batch" or "totem-spell", "shown", pick.reason and 0 or 1)
    return true
end

-- Check evidence again at the moment of publication. A verified named result wins over
-- unrelated opaque misses and over a white extra hit, and resolves immediately whenever it
-- arrives unless a newer trigger on the same target could own it.
function Totem.Resolve(at, wf, target, proof, tail, away, namedOnly, loose, extraOwn)
    if not wf or not wf.payload.confirmed or wf.target ~= target then return false end
    if wf.totemResolved then return true end
    if wf.totemClosed then return false end
    local waiters = state.totemWaiters
    if not waiters then waiters = {}; state.totemWaiters = waiters end
    local w
    for _, existing in ipairs(waiters) do
        if existing.wf == wf then w = existing; break end
    end
    local effTail = tail or K.LOOSE_TAIL
    local freeEnd = math.min(at + effTail, (wf.at or at) + 0.15)
    local killed = target and (target.deathAt
        or (target.killedAt and target.awayAt and target.awayAt >= target.killedAt
            and target.awayAt - target.killedAt <= 0.05))
    local lostEarly = target and target.awayAt and not killed and target.awayAt < freeEnd
    local mustNamed = namedOnly == true or lostEarly == true
    if w then
        if tail and tail > w.tail then w.tail = tail end
        if away then w.away = true end
        if loose then w.loose = true end
        if extraOwn then w.extraOwn = true end
        if lostEarly then w.lostEarly = true end
        if namedOnly == false then w.explicitNamedOnly = false
        elseif namedOnly == true then w.explicitNamedOnly = true end
        if mustNamed then w.namedOnly = true
        elseif namedOnly == false and not w.lostEarly then w.namedOnly = false end
        if proof and not w.proof then w.proof = proof end
    else
        w = { at = at, wf = wf, target = target, owner = state, epoch = win.epoch,
            proof = proof, tail = effTail, away = away == true,
            namedOnly = mustNamed, explicitNamedOnly = namedOnly == true,
            lostEarly = lostEarly == true, loose = loose == true, extraOwn = extraOwn == true }
        waiters[#waiters + 1] = w
    end
    local endAt = math.max(w.at + K.HIT_LAG_SURE, w.at + w.tail)
    if TryResolveWaiter(w, ns.Now() >= endAt - 1e-6) then return true end
    if not w.scheduled or (w.scheduledAt or 0) < endAt then
        w.scheduled, w.scheduledAt = true, endAt
        ns.After(math.max(0, endAt - ns.Now()), function()
            if w.scheduledAt == endAt then TryResolveWaiter(w, true) end
        end)
    end
    return false
end

function Totem.BindPreviousTarget(now)
    local prev = state.prevTarget
    if not prev or not state.prevTargetAt or now - state.prevTargetAt < 0 or now - state.prevTargetAt > K.HIT_LAG_SURE then
        return false
    end
    if state.lastTotemProcAt and now - state.lastTotemProcAt >= 0 and now - state.lastTotemProcAt < K.WF_REPEAT
        and not Totem.HasNewTrigger(state.lastTotemProcAt, prev)
        and not Totem.HasNewTrigger(state.lastTotemProcAt, state.target) then
        return false
    end
    if state.mainAt or (state.totemCastAt and state.totemCastAt >= state.prevTargetAt) then return false end
    if Totem.HasActiveWaiter(prev) then return false end
    local named, names = nil, 0
    for _, e in ipairs(state.physLines or {}) do
        if e.target == state.target and now - e.at >= 0 and now - e.at <= K.HIT_LAG_SURE then
            return false
        end
        if e.target == prev and not e.used and (e.kind == "totem" or e.kind == "miss")
            and now - e.at >= 0 and now - e.at <= K.HIT_LAG_SURE then
            names, named = names + 1, e
        end
    end
    if names ~= 1 or not named.verified then return false end
    state.wfAnchor = { anchor = named.anchor or state.prevTargetAnchor or {} }
    local origin = { prevEntry = named }
    local created = Windfury(now, "cd", nil, nil, nil, "totem", origin)
    state.wfAnchor = nil
    if not created or not state.wf then return false end
    local wf = state.wf
    wf.family, wf.target, wf.cdAt = "totem", prev, now
    wf.payload.away = true
    state.lastLooseAt, state.lastLooseTriggerAt = now, named.at
    state.lastTotemProcAt, state.lastTotemTriggerAt, state.lastTotemProcTarget = now, named.at, prev
    RecNote(now, "=totem:prev")
    Totem.Resolve(named.at, wf, prev, ns.CaptureLogProof and ns.CaptureLogProof(), K.LOOSE_TAIL, true, true, true)
    return true
end

local function LooseTotem(at, id)
    local owner, target = state, state.target
    -- Ignore a duplicate callback within WF_REPEAT when no new Windfury-capable trigger
    -- intervened since the previous proc (including across a target switch with no new attack).
    if state.pendingLoose and state.pendingLoose.target == target
        and not Totem.HasNewTrigger(state.pendingLoose.at, target) then
        return
    end
    local prev = state.prevTarget
    local prevWindow = prev and state.prevTargetAt
        and at - state.prevTargetAt >= 0 and at - state.prevTargetAt <= K.HIT_LAG_SURE
    local procSince = state.lastTotemTriggerAt or state.lastTotemProcAt
    local newOnTarget = procSince and Totem.HasNewTrigger(procSince, target)
    local newOnPrev = procSince and prevWindow and Totem.HasNewTrigger(procSince, prev)
    -- On the same target, ignore duplicate callbacks synchronously so a duplicate never leaves
    -- cdWait behind for a same-frame non-proc swing. Across a target switch, defer
    -- the duplicate check to confirm() so a same-frame cast or swing on the new target can claim it.
    if state.lastTotemProcAt and state.lastTotemProcTarget == target
        and at - state.lastTotemProcAt >= 0 and at - state.lastTotemProcAt < K.WF_REPEAT
        and not newOnTarget and not newOnPrev then
        if state.wf and state.wf.family == "totem" and state.wf.totemResolved and ns.OnWindfurySpellResolved then
            pcall(ns.OnWindfurySpellResolved, at)
        end
        return
    end
    local looseSince = state.lastLooseTriggerAt or state.lastLooseAt
    if state.lastLooseAt and at - state.lastLooseAt >= 0 and at - state.lastLooseAt < K.WF_REPEAT
        and not Totem.HasNewTrigger(looseSince, target)
        and not (prevWindow and Totem.HasNewTrigger(looseSince, prev)) then
        if state.wf and state.wf.family == "totem" and state.wf.totemResolved and ns.OnWindfurySpellResolved then
            pcall(ns.OnWindfurySpellResolved, at)
        end
        return
    end
    local prevPending = state.pendingLoose
    if prevPending and prevPending.target == target then
        state.pendingLoose = nil
        prevPending.confirm(false)
    end
    state.cdWait, state.cdWaitId = at, id
    local proof = ns.CaptureLogProof and ns.CaptureLogProof()
    local anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()
    local castAt = state.totemCastAt
    -- If this callback arrived right after a target switch with no attack on the new target yet,
    -- while the previous target had a recent Windfury-capable trigger and no active waiter, hold it
    -- provisionally so a same-frame attack on the new target still claims it, otherwise bind it to
    -- the previous target (namedOnly) so target B's death never overwrites target A's result.
    local prevBind
    if prevWindow and state.prevTriggerAt and at - state.prevTriggerAt >= 0 and at - state.prevTriggerAt <= K.HIT_LAG_SURE
        and not state.mainTriggerAt and not (state.totemCastAt and state.totemCastAt >= state.prevTargetAt)
        and not Totem.HasActiveWaiter(prev) then
        local hasNewLine = false
        for _, e in ipairs(state.physLines or {}) do
            if e.target == target and at - e.at >= 0 and at - e.at <= K.HIT_LAG_SURE then
                hasNewLine = true; break
            end
        end
        if not hasNewLine then
            prevBind = { target = prev, anchor = state.prevTargetAnchor, at = state.prevTriggerAt,
                switchAt = state.prevTargetAt }
        end
    end
    local function LooseTriggerAt(t)
        local effCastAt = state.totemCastAt or castAt
        local candCast = (effCastAt and effCastAt <= at and at - effCastAt <= K.PROC_LAG) and effCastAt or nil
        local latest = state.hands[0]
        local candExtra = (latest and latest.target == t and latest.at <= at and at - latest.at <= K.PROC_LAG
            and win.token and win.token.extraAnnounced) and latest.at or nil
        if candCast and candExtra then return math.max(candCast, candExtra) end
        return candCast or candExtra or at
    end
    local loose = { at = at, target = target, prevBind = prevBind }
    local wf
    local function confirm(away)
        if wf then return wf end
        if state ~= owner or state.target ~= target or state.cdWait ~= at then return end
        state.cdWait = nil
        if state.pendingLoose == loose then state.pendingLoose = nil end
        local confirmedSince = state.lastTotemTriggerAt or state.lastTotemProcAt
        local confirmedNewOnTarget = confirmedSince and Totem.HasNewTrigger(confirmedSince, target)
        local confirmedNewOnPrev = confirmedSince and prevWindow and Totem.HasNewTrigger(confirmedSince, prev)
        if state.lastTotemProcAt and at - state.lastTotemProcAt >= 0 and at - state.lastTotemProcAt < K.WF_REPEAT
            and not confirmedNewOnTarget and not confirmedNewOnPrev then
            return
        end
        local usePrev = false
        if prevBind and not state.mainTriggerAt
            and not (state.totemCastAt and state.totemCastAt >= prevBind.switchAt)
            and not Totem.HasActiveWaiter(prevBind.target) then
            usePrev = true
            for _, e in ipairs(state.physLines or {}) do
                if e.target == target and at - e.at >= 0 and at - e.at <= K.HIT_LAG_SURE then
                    usePrev = false; break
                end
            end
        end
        if usePrev then
            state.wfAnchor = { anchor = prevBind.anchor or {} }
        elseif away then
            state.wfAnchor = { anchor = anchor or {} }
        end
        local created = Windfury(at, "cd", nil, nil, nil, "totem", loose)
        state.wfAnchor = nil
        if not created then return end
        wf = state.wf
        wf.family, wf.cdAt = "totem", at
        if usePrev then
            wf.target = prevBind.target
            wf.payload.away = true
            state.lastTotemProcAt, state.lastTotemTriggerAt, state.lastTotemProcTarget = at, prevBind.at, prevBind.target
            RecNote(at, "=totem:prev")
            Totem.Resolve(prevBind.at, wf, prevBind.target, proof, K.LOOSE_TAIL, true, true, true)
        else
            local trigAt = LooseTriggerAt(target)
            state.lastLooseAt, state.lastLooseTriggerAt = at, trigAt
            state.lastTotemProcAt, state.lastTotemTriggerAt, state.lastTotemProcTarget = at, trigAt, target
            local looseTail = K.LOOSE_TAIL + math.max(0, at - trigAt)
            Totem.CapWaiters(target, trigAt, wf)
            RecNote(at, "=totem:loose")
            -- Leave lostEarly in Totem.Resolve to enforce namedOnly on live early target switches
            -- while allowing same-frame killing blows (deathAt/killedAt set) to resolve via deadFreeOk.
            Totem.Resolve(trigAt, wf, target, proof, looseTail, away, false, true)
        end
        return wf
    end
    loose.confirm = confirm
    loose.onTargetChanged = function()
        if state.pendingLoose == loose then state.pendingLoose = nil end
        local bound = confirm(true)
        if bound and not bound.totemResolved then
            local boundTarget = bound.target
            local isPrev = prevBind and boundTarget == prevBind.target
            local trigAt = isPrev and prevBind.at or LooseTriggerAt(boundTarget)
            local looseTail = K.LOOSE_TAIL + math.max(0, at - trigAt)
            Totem.Resolve(trigAt, bound, boundTarget, proof, looseTail, true, isPrev, true)
        end
    end
    state.pendingLoose = loose
    ns.After(0, function()
        if state ~= owner or state.pendingLoose ~= loose then return end
        state.pendingLoose = nil
        confirm(false)
    end)
end

-- Keep a short history because a totem callback can follow its damage line.
-- A readable spell identifies the attack. An opaque physical hit immediately
-- after a player's physical cast could belong to that cast.
K.CAST_LINE = K.PROC_LAG
function SpellLine(now, kind, event, rawSpell)
    if kind ~= "own" or event ~= "SPELL_DAMAGE" or rawSpell == false then return nil end
    if Plain(rawSpell) and type(rawSpell) == "number" then
        if K.TOTEM_CD[rawSpell] or (ns.TotemProc and ns.TotemProc(rawSpell, now)) then return "totem" end
        return "other"
    end
    local at = state.castLineAt
    if at ~= nil and now - at >= 0 and now - at <= K.CAST_LINE then
        if now == at or not state.castLineHit then return "cast" end
    end
    return "free"
end
local function PhysLine(now, text, line, verified, own, routedToPrev, event)
    -- PARTY_KILL is a meta line for the preceding blow; preserve same-frame physPending and lineKind.
    if event == "PARTY_KILL" then return end
    state.lineKind, state.lineKindAt = line, now
    state.lineTold = own   -- an own line goes on to D.OnOwnSpellLine, which leaves it as told here
    -- An intervening heal or non-physical magic miss line between an opaque SPELL_DAMAGE and its
    -- UNIT_COMBAT must not clear the pending damage line before UnknownTotemSchool/PhysHit runs.
    if event == "SPELL_HEAL" or event == "SPELL_PERIODIC_HEAL" or event == "SPELL_BUILDING_HEAL" then return end
    if line == nil and (event == "SPELL_MISSED_IMMUNE" or event == "SPELL_MISSED_RESIST"
        or event == "SPELL_MISSED_ABSORB" or event == "SPELL_MISSED_REFLECT") then return end
    local prev = state.physPending
    if line == nil and prev and prev.target == state.target and prev.at == now
        and (prev.kind == "free" or prev.kind == "totem")
        and event and (K.SPELL_MISS_REASON[event] or event:find("^SPELL_MISSED")) then return end
    if prev and prev.target == state.target and prev.at == now
        and prev.kind ~= "totem" and prev.kind ~= "unknown miss"
        and (event == "SPELL_PERIODIC_DAMAGE" or event == "SWING_DAMAGE"
            or event == "RANGE_DAMAGE" or event == "DAMAGE_SHIELD") then
        state.physDisplacedAt, state.physDisplacedTarget = prev.at, prev.target
        if prev.unpaired then prev.unpaired.excluded = true; prev.unpaired = nil end
    end
    if not routedToPrev and not ns.wfAmounts and (line == "free" or line == "cast")
        and prev and prev.target == state.target and prev.at == now
        and (prev.kind == "free" or prev.kind == "cast" or prev.kind == "uncertain hit") then
        prev.count = (prev.count or 1) + 1
        prev.batched = true
        prev.text = nil
        if prev.unpaired then prev.unpaired.excluded = true; prev.unpaired = nil end
        if line == "cast" and prev.kind == "free" then
            prev.kind, prev.castAt = "cast", state.castLineAt
        end
        return
    end
    if prev and prev.at == now and prev.unpaired then prev.unpaired.excluded = true end
    state.physPending = nil
    if routedToPrev or ns.wfAmounts or not line or line == "other" then return end
    if line == "totem" then state.physPending = Totem.Entry(now, line, text, verified)
    else
        local pending = { at = now, target = state.target, kind = line, text = text, count = 1,
            castAt = line == "cast" and state.castLineAt or nil }
        if line == "free" and not ns.sealClass and text then
            pending.unpaired = Totem.Entry(now, "unpaired", text, false)
        end
        state.physPending = pending
    end
end
local function PhysHit(now, action, school, amount, flag)
    if action == "HEAL" then return end
    local e = state.physPending
    -- A same-frame non-physical magic miss result (e.g. Flame Wrath IMMUNE on a Banshee) must not
    -- clear or consume a pending physical SPELL_DAMAGE hit in the same frame.
    if e and e.target == state.target and e.at == now
        and (e.kind == "free" or e.kind == "cast" or e.kind == "totem")
        and (action == "IMMUNE" or action == "RESIST" or action == "ABSORB" or action == "REFLECT") then
        return
    end
    -- Remaining credits from a previous frame's AoE batch (e.g. off-target Flame Wrath / Consecration)
    -- expire cleanly on frame boundary without vetoing a next-frame hit as "uncertain hit".
    if e and e.batched and e.at ~= now then
        state.physPending = nil
        return
    end
    if e and e.batched and e.target == state.target and e.at == now and action == "WOUND" then
        e.count = (e.count or 1) - 1
        if e.count <= 0 then state.physPending = nil end
        if type(school) == "number" and school % 2 == 1 then
            if e.kind == "free" then
                if not Plain(amount) or amount ~= nil then
                    local entry = Totem.Entry(now, "free", nil, true)
                    entry.hit = { amount = amount, crit = (Plain(flag) and flag == "CRITICAL") == true }
                else
                    Totem.Entry(now, "uncertain hit")
                end
            else
                local entry = Totem.Entry(now, e.kind)
                if e.kind == "cast" then
                    entry.castAt = e.castAt
                    if e.castAt == state.castLineAt and now - e.castAt <= K.SAME_FRAME then
                        state.castLineHit = true
                    end
                    Totem.AddStamp(state.target, "castLandedAts", now)
                end
            end
        end
        return
    end
    state.physPending = nil
    if not e then
        if state.physDisplacedTarget == state.target and state.physDisplacedAt
            and action == "WOUND" and type(school) == "number" and school % 2 == 1
            and now == state.physDisplacedAt then
            Totem.Entry(state.physDisplacedAt, "uncertain hit")
            state.physDisplacedAt, state.physDisplacedTarget = nil, nil
        end
        return
    end
    if e.kind == "unknown miss" then
        if e.target == state.target and e.at == now then
            if e.reason == nil then
                if action == "IMMUNE" or action == "RESIST" or action == "ABSORB" or action == "REFLECT" then
                    e.nonPhysMiss = action
                elseif action == "DODGE" or action == "PARRY" or action == "MISS" then
                    e.verified = true
                    e.reason = "avoided"
                end
            else
                e.verified = e.reason == action
            end
        end
        return
    end
    if ns.sealClass and school == 32 and action == "WOUND" and e.kind == "free" and e.text
        and e.target == state.target and e.at == now then
        local f = state.nameFrame
        if f and f.at == now then f.pairedShadow = (f.pairedShadow or 0) + 1 end
    end
    if e.target ~= state.target or action ~= "WOUND"
        or type(school) ~= "number" or school % 2 ~= 1 then
        if e.at == now and e.unpaired then e.unpaired.excluded = true end
        return
    end
    if e.at == now then
        if e.unpaired then e.unpaired.excluded = true end
        local ucHit = (not Plain(amount) or amount ~= nil)
            and { amount = amount, crit = (Plain(flag) and flag == "CRITICAL") == true } or nil
        if e.kind == "totem" then
            e.verified = true
            if ucHit then e.ucHit = ucHit end
            Totem.Notify(e.target)
        else
            local entry = Totem.Entry(now, e.kind, e.text, true)
            if ucHit then entry.ucHit = ucHit end
            if e.kind == "cast" then
                entry.castAt = e.castAt
                if e.castAt == state.castLineAt and now - e.castAt <= K.SAME_FRAME then
                    state.castLineHit = true
                end
                Totem.AddStamp(state.target, "castLandedAts", now)
            end
        end
    elseif now > e.at and now - e.at <= K.BURST_GAP and e.kind ~= "totem" then
        -- A physical UNIT_COMBAT arriving in the next frame after an opaque own spell line
        -- cannot safely supply a damage amount, and must still mark the window uncertain so a
        -- later foreign physical line cannot stand in for the totem.
        if e.unpaired then e.unpaired.excluded = true end
        local u = Totem.Entry(e.at, "uncertain hit")
        u.crossFrame = true
    end
end

function D.OnWindfuryCooldown(now, old, fresh, id, totem, active, edge, untracked)
    if K.WEAPON_CD[id] and active == false then
        -- Invalidate an earlier unknown candidate too. A later line must
        -- not turn a readable inactive callback into a first proc.
        local record = WeaponRecord()
        if record then record.weaponCandidate, record.weaponInactive = nil, true end
        state.weaponWait = nil
        old = true
    end
    if old then
        ns.Trace("WF", "cdold")
        RecNote(now, "=cd:end")
        if K.WEAPON_CD[id] and ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, now) end
        return
    end
    -- WCL A4: >=1504 ms between weapon procs. A readable fresh beginning or
    -- observed API edge can separate start/end, but cannot waive the ICD.
    if K.WEAPON_CD[id] then
        -- untracked: the client read the cooldown inactive at a proc and never active (Forever,
        -- one callback per proc, none at its end). Then no callback is an end, and
        -- only the weapon's own interval (CD_END) parts two procs.
        local candidate = { at=now, fresh=fresh or untracked == true, active=active, edge=edge, event=true,
            target=state.target, owner=state, quiet=active == nil and (untracked == true or not WeaponMaybeEnd(now)) }
        if not BindWeapon(now, candidate) and not D.LostWeaponProc(now, candidate) then state.weaponWait = candidate end
        return
    end
    if (totem or K.TOTEM_CD[id]) and not ns.wfAmounts then
        Totem.AddStamp(state.target, "totemCdAts", now)
        if ns.sealClass and state.procAvoided == now then
            local burst = state.burst
            if burst and burst.owned and not burst.dropped and burst.payload and burst.proc then Present(burst) end
        end
    end
    if (totem or K.TOTEM_CD[id]) and Totem.Confirm(now) then return end
    if (totem or K.TOTEM_CD[id]) and not ns.wfAmounts and Totem.BindPreviousTarget(now) then return end
    -- The kill can be followed by its cooldown in the very same frame, after target loss.
    -- It is proof for that ended window only, never for a new target's main hand.
    local token = win.token
    local endedMain = state.endedMain
    local endedMatch = endedMain and (endedMain.at == now
        or (ns.wfAmounts and now > endedMain.at and now - endedMain.at <= K.PROC_LAG and LostBatch(now) ~= nil))
    if not state.mainAt and endedMatch and (totem or K.TOTEM_CD[id]) then
        -- Its own card at the swing's plate (a shaman's report): as the totem's, so that
        -- a weapon proc of the same kill, before it or after, keeps one of its own.
        state.wfAnchor = { anchor = state.endedMain.anchor or {} }
        local made = Windfury(now, "cd", nil, nil, nil, "totem")
        state.wfAnchor = nil
        if made then
            if not ns.wfAmounts and state.prevTarget then
                state.wf.family, state.wf.target, state.wf.cdAt = "totem", state.prevTarget, now
                state.wf.payload.away = true
                state.lastTotemProcAt, state.lastTotemProcTarget = now, state.prevTarget
                Totem.Resolve(now, state.wf, state.prevTarget, ns.CaptureLogProof and ns.CaptureLogProof(), K.TYPED_TAIL, true, true)
            else
                D.LostTotemProc(now, state.wf.payload)
            end
        end
        state.wf.payload.away = true
        if token and token.owner == state and token.at == now and win.killed and token.target ~= state.target then
            win.wfConfirmed = true
            token.wf, token.death = state.wf, state.wf
        end
        return
    end
    -- Weapon and Totem signs stay separate even when they share the root swing.
    if totem or K.TOTEM_CD[id] then state.totemCdAt = now end
    if (totem or K.TOTEM_CD[id]) and ShamanStormTotem(now) then return end
    if not CooldownSign(now, id) then
        if (totem or K.TOTEM_CD[id]) and not ns.wfAmounts then
            LooseTotem(now, id)
        else
            state.cdWait, state.cdWaitId = now, id
        end
    end
    -- Echo confirms any landed extra attack, including HoJ/Reckoning. Public group damage
    -- additionally needs the totem's proc event bound to this window's original swing.
    -- Before the extra swing (19 of 19 in the first recordings) or after it in the same window
    -- (trace-wf-group-e: the event behind the extra swing and its line, 10 of 11): one proc either way.
    if (totem or K.TOTEM_CD[id]) and win.at and now >= win.at and now - win.at <= WindowTail()
        and (state.wfCdSwing == win.at or (win.extras >= 1 and win.extraAt and now >= win.extraAt)) then
        win.wfConfirmed = true
        if win.typed and win.extraAt then
            local pending = win.token
            ns.After(K.FRAME_LATER, function() TypedMiss(pending) end)
        end
    end
    if state.targetDeathAt == now then D.OnTargetDeath(now, false) end
end

-- Hand of Justice's sound (sndHoJ): one extra attack, and no Windfury signal with it by the time a
-- totem's or weapon's callback has come (they come in the swing's frame or just after). The rest is what
-- is worn and learned (Events.lua, ns.HojOnly). A confirmed Windfury within WF_REPEAT stays quiet too.
do
    local lastHojWindfury
    local pendingHoj = {}
    -- GetTime gives seconds. Compare absolute timestamps on the same microsecond grid,
    -- so adding 0.6 and receiving two independently rounded timestamps give the same boundary.
    local function Microseconds(seconds)
        return math.floor(seconds * 1000000 + 0.5)
    end
    local HOJ_WAIT = 0.3
    local lookback = Microseconds(K.WF_REPEAT)
    local waitMicros = Microseconds(HOJ_WAIT)

    -- A timer can run long after its decision window. An observation change only
    -- invalidates attacks whose window is still open when the change arrives.
    function D.HojCoverage(now, since)
        if not next(pendingHoj) then return since end
        local stamp = Microseconds(now)
        local start = since and Microseconds(since)
        for play, attack in pairs(pendingHoj) do
            if stamp <= attack + waitMicros and (not start or start >= attack - lookback) then
                pendingHoj[play] = nil
            end
        end
        return since
    end
    function D.HojWindfury(now)
        lastHojWindfury = Microseconds(now)
        D.HojCoverage(now, nil)
    end
    function D.ClearHoj()
        pendingHoj = {}
        lastHojWindfury, ns.hojOtherSwing = nil, nil
    end
    function D.HojSound(now, count)
        local db = ns.db
        if not (db and ns.ProcsOn(db)) or db.sndHoJ == "none" or (count ~= nil and count ~= 1) then return end
        local since = ns.HojCoveredSince()
        local attack = Microseconds(now)
        local first, last = attack - lookback, attack + waitMicros
        if not since or Microseconds(since) >= first or not ns.HojOnly() then return end
        local unsafeSwing = ns.hojOtherSwing
        if unsafeSwing and Microseconds(unsafeSwing) >= first then return end
        if lastHojWindfury and lastHojWindfury >= first then return end
        local wf = state.wf
        -- Schedule strictly after the inclusive signal window. A callback at its boundary
        -- counts in either dispatch order, even when timers run first in the frame.
        local function play()
            if not pendingHoj[play] then return end
            pendingHoj[play] = nil
            if ns.db ~= db or not ns.ProcsOn(db) or db.sndHoJ == "none" then return end
            local cur = state.wf
            local previous = wf and wf.payload.confirmed and Microseconds(wf.at)
            local current = cur and cur.payload.confirmed and Microseconds(cur.at)
            local quiet = (previous and previous >= first and previous <= last)
                or (current and current >= first and current <= last)
            if quiet or not ns.HojOnly() then
                ns.Trace("HOJ", quiet and "wf" or "other")
                return
            end
            ns.Trace("HOJ", "play")
            ns.PlaySoundKey(db.sndHoJ)
        end
        pendingHoj[play] = attack
        ns.After(HOJ_WAIT + K.FRAME_LATER, play)
    end
end

function D.OnCombatText(now, kind, data)
    if not Plain(kind) then return end
    if ns.DEV then ns.count.combatText = ns.count.combatText + 1 end
    if kind ~= "EXTRA_ATTACKS" then return end
    if ns.DEV then ns.count.extraText = ns.count.extraText + 1 end
    local count = Plain(data) and tonumber(data) or nil
    Windfury(now, "text", count)
    D.HojSound(now, count)
    -- The extra attacks of the swing it came with, for that swing's seal hits.
    local swing = state.swingAt
    if swing and now - swing >= 0 and now - swing <= K.PROC_LAG then
        ExtraAttack(swing, (count and count >= 1) and math.min(count, K.MAX_HITS) or 1, "CT")
    end
end

-- Close the trace burst when the next one starts. Its public deadline remains independent;
-- everything that reads an open burst checks its age.
local function Close(burst)
    if burst.dropped or not ns.db.trace then return end
    local p = burst.payload
    -- Last, the hits taken for its extra attacks' (ExtraAttack), where there were any.
    local extra = burst.total - Heard(burst)
    ns.Trace("BURST", burst.total, burst.owned and 1 or 0, p and p.command, p and p.stacks, extra > 0 and extra or nil)
end

-- A hit the target took. amount may be secret and is only carried along. own: what the player's
-- own lines say of it (see the top of the file): true, false, or nil for nothing told.
function D.OnTargetHit(now, action, flag, amount, school, own, lineKind, spellProof, hitSpell)
    -- The record: that a result came on the target, its kind and whether physical; no amount.
    local readable = Plain(action) and Plain(school)
    if readable and RecCanNote(now) then
        -- With what the player's own line told of it: C or R a seal's spell, o another named spell,
        -- t the ground, ' the line's kind only (/hc check). Never an amount.
        local base = K.U_HIT_TOKENS[action == "WOUND"][type(school) == "number" and (school % 2 == 1 and "p" or (school % 4 >= 2 and "h" or "m")) or "?"]
        if lineKind then
            local told
            if spellProof == "seal" and hitSpell and ns.SealHitKind then told = ns.SealHitKind(hitSpell) or "s"
            elseif spellProof == "consecration" then told = "t"
            elseif spellProof == "other" then told = "o"
            else told = "'" end
            RecNote(now, base, told)
        else
            RecNote(now, base)
        end
    end
    local observed = state.swingRecord
    local dead
    if ns.sealClass or (state.weaponBatch and state.weaponBatch.record == observed) then
        dead = ObserveTargetDeath(observed)
    end
    if not readable then return end
    if dead == false and action == "WOUND" and observed.ownKillAt and now > observed.ownKillAt + K.BURST_GAP then
        observed.survivedKillAt = observed.ownKillAt
    end
    if own == true and lineKind and spellProof == "other" and hitSpell then
        -- This includes positively identified ranged Judgements. Resolve only
        -- the matching cast; earlier unidentifiable amounts remain tainted.
        ResolveCastResult(now, hitSpell)
    end
    local judgement = state.judgement
    if lineKind == "RANGE_DAMAGE" or lineKind == "DAMAGE_SHIELD" or lineKind == "SPELL_PERIODIC_DAMAGE" then
        if lineKind == "RANGE_DAMAGE" and school == 2 and judgement and judgement.target == state.target
            and now >= judgement.at and now - judgement.at <= K.HIT_LAG_SURE then
            local explicitJ = spellProof == "other" and hitSpell
                and (hitSpell == 20271 or ns.HolyNamed(hitSpell, ns.SealHitKind(hitSpell)) == "J")
            local foreignSpell = spellProof ~= nil and not explicitJ
            if not foreignSpell then
                judgement.separate = true
                if own == true and not judgement.interrupted and judgement.record == state.swingRecord then
                    judgement.rangeHits = (judgement.rangeHits or 0) + 1
                    if not explicitJ then ResolveCastResult(now, 20271) end
                    if explicitJ then judgement.named = true end
                    if judgement.lateBurst and judgement.lateBurst.owned
                        and (not judgement.lateBurst.dropped or judgement.lateBurst.droppedAt == now) then
                        Present(judgement.lateBurst)
                    end
                end
                local burst = state.burst
                if burst and burst.judgement == judgement then burst.judgementRemoved = true end
            end
        end
        return -- known ranged/shield/periodic hits are never seal copies or white results
    end
    if judgement and now >= judgement.at and now - judgement.at <= K.HIT_LAG_SURE
        and type(school) == "number" and school % 4 >= 2 and AloneWithoutPet()
        and (K.AVOIDED[action] or action == "RESIST") then judgement.avoided = true end
    -- A late miss can name the reason only if the player was and still is alone
    -- without a pet. A group's first avoided result has no trustworthy owner.
    local wait = state.wfAwait
    if wait and wait.solo and AloneWithoutPet() and type(school) == "number" and school % 2 == 1
        and K.AVOIDED[action] and now - wait.at >= K.AVOID_FROM and now - wait.at <= K.AVOID_TO then
        state.wfAwait = nil
        if not wait.lost then
            wait.payload.reason, wait.payload.awaiting, wait.payload.again = action, nil, true
            EmitWindfury(wait.payload)
            Decide("WFR", action, "shown", 0)
        end
    end
    -- No own line is negative source evidence, even for several hits in a
    -- row. Retribution Aura and other players can both supply such Holy hits;
    -- neither disables the classifier and promotes the next hit to our own.
    -- A physical hit with the player's own line before it is a spell's (Strength of Stone), no
    -- swing's result: a white hit's own line came with the swing.
    -- A shaman's Windfury Weapon strikes in the swing's own moment (WeaponStrike), before that.
    if type(school) == "number" and school % 2 == 1 and (action == "WOUND" or K.AVOIDED[action]) then
        local crit = Plain(flag) and flag == "CRITICAL"
        -- Its line as for Windfury's card (SpellLine): not a cast's own, not another spell's by its ID.
        if ns.sealClass and own == true and lineKind == "SPELL_DAMAGE" and action == "WOUND"
            and state.lineKindAt == now then
            TotemLanded(now, state.lineKind)
            local cast = state.spellTotemSeal
            if cast and cast.target == state.target and now >= cast.at and now - cast.at <= K.PROC_LAG then
                if cast.physical or (state.lineKind ~= "free" and state.lineKind ~= "totem") then cast.ambiguous = true end
                cast.physical = now
            end
        end
        local taken = ns.wfAmounts and WeaponStrike(now, action, amount, crit, own)
        if not (taken or own) then Result(now, K.AVOIDED[action] == true, amount, crit) end
    end
    local pending = state.burst
    if ns.sealClass and action=="WOUND" and type(school)=="number" and school%2==1
        and own~=true and pending and pending.procCredit and not pending.published
        and now>=pending.procCredit and now-pending.procCredit<=K.HIT_LAG_SURE then
        pending.sourceConflict=true
    end
    -- Flame Wrath (11809), Damage-Proc Trinkets (Heart of Wyrmthalak, Highborne Research Tablet, Maelstrom),
    -- observed-only Physical weapon procs (Rumination 278218) and custom damage-proc items (EndgameProcs.lua).
    if action == "WOUND" and type(school) == "number" and own == true and lineKind == "SPELL_DAMAGE"
        and (school == 1 or school == 4 or school == 8 or school == 16 or school == 32 or school == 36 or school == 64)
        and ns.EndgameProcs and (ns.EndgameProcs.OnTargetSpellHit or ns.EndgameProcs.OnTargetFireHit) then
        if ns.EndgameProcs.OnTargetSpellHit then
            ns.EndgameProcs.OnTargetSpellHit(now, action, flag, amount, school, own, lineKind, hitSpell)
        elseif school == 4 then
            ns.EndgameProcs.OnTargetFireHit(now, action, flag, amount, school, own, lineKind)
        end
    end
    -- What follows is about seals. A shaman listens to the target's hits too, for what Windfury
    -- did, and has no part in a paladin's Holy hits on the same target.
    if action ~= "WOUND" or not ns.sealClass then return end
    if ns.DEV then ns.count.targetHit = ns.count.targetHit + 1 end
    if school ~= 2 then
        -- Non-Holy own hit (e.g. Touch of the Grave, EZ-Thro Grenade, Windfury Totem) in a
        -- projectile's lineCandidateAt frame proves that damage line was not Hammer of Wrath.
        if own == true then
            for _, cast in ipairs(state.pendingHolyCasts) do
                if cast.projectile and not cast.area and cast.lineCandidateAt == now then
                    if cast.resolvedOffTargetAt == now then
                        cast.resolved, cast.resolvedOffTargetAt = nil, nil
                        if state.nameFrame and state.nameFrame.at == now then state.nameFrame.resolvedProjectile = nil end
                    end
                    cast.lineAt, cast.lineCandidateAt, cast.namedLine = nil, nil, nil
                end
            end
        end
        return -- both seals are pure Holy, never a mixed-school item proc
    end
    -- Hammer of Wrath often delivers SPELL_DAMAGE in an earlier frame and its Holy UNIT_COMBAT
    -- impact 35-160 ms later without a same-frame line (seen in LBRS). Record that split-frame
    -- impact so the projectile settles before the next swing; same-frame impacts keep the path below.
    if own ~= true and (not state.swingRecord or now - state.swingRecord.at > K.HIT_LAG_SURE) then
        for _, cast in ipairs(state.pendingHolyCasts) do
            if cast.projectile and not cast.area and cast.lineAt and not cast.ucAt
                and cast.target == state.target and now > cast.lineAt
                and now - cast.lineAt <= K.HIT_LAG_SURE and not HolyResolved(cast, cast.target) then
                cast.ucAt = now
                if not ns.InGroup() then ResolveHoly(cast, cast.target) end
            end
        end
    end
    if ns.DEV then ns.count.holyHit = ns.count.holyHit + 1 end
    -- Someone else's, by the player's own lines: no part of the player's bursts, nor their end.
    if own ~= true then return end
    if not ns.wfAmounts then Totem.AddStamp(state.target, "holyHitAts", now) end
    local frame = lineKind == "SPELL_DAMAGE" and NameFrame(now) or nil
    if frame then
        frame.hits = frame.hits + 1
        local name
        if spellProof == "consecration" then name = "T"
        elseif hitSpell then name = hitSpell == 20271 and "J" or ns.HolyNamed(hitSpell, ns.SealHitKind(hitSpell)) end
        if name then
            if not frame.hitNames then frame.hitNames = {} end
            frame.hitNames[name] = true
        elseif name == nil then
            frame.unnamedHits = frame.unnamedHits + 1
            frame.totalUnnamedHits = (frame.totalUnnamedHits or 0) + 1
            -- If a direct Holy cast's CD arrived earlier in this exact same frame
            -- (before UNIT_COMBAT), let this single own hit back it cleanly.
            -- For single non-release seal hits (C/R), record preHitSeal for NamedSeal
            -- without setting frame.covered so a killing release never disambiguates by CD order.
            if frame.preHitNames and frame.preHitNames > 0 and frame.hits == 1
                and frame.lines == 1 and #frame.names == 1 and not frame.missed and not frame.has.J then
                local only = frame.names[1]
                if only:sub(1, 2) == "o:" then
                    frame.covered = 1
                    frame.unnamedHits = 0
                    frame.unbacked = nil
                elseif only == "C" or only == "R" then
                    frame.preHitSeal = only
                end
                frame.preHitNames = 0
            end
        end
    end
    local record = state.swingRecord
    local casts = state.pendingHolyCasts
    if lineKind and spellProof == nil
        and (not record or now - record.at > K.HIT_LAG_SURE) then
        -- A sole cast's complete pre-swing hit group is already separate.
        -- Do not apply this to hits inside an older swing's still open window.
        local only
        for _, cast in ipairs(casts) do
            if PendingHoly(cast, now) and not HolyResolved(cast, state.target) then
                if only then only = false; break end
                only = cast
            end
        end
        local competing = only and only.projectile and (Consecration.Active(now)
            or Consecration.Near(now) or (state.reactiveHolyUntil and now <= state.reactiveHolyUntil)
            or (ns.ReactiveHolyRisk and ns.ReactiveHolyRisk()) or (ns.EyeWhy and ns.EyeWhy()))
        if only and (only.area or only.target == state.target) and not competing then
            ResolveHoly(only, state.target)
            -- A separately settled projectile is not a pre-swing seal group.
            if only.projectile then return end
        end
    end
    -- Only a normal nonsecret source+target+spell link may settle the spell
    -- identity. A protected HIVE spell color itself does not distinguish the
    -- ground tick (SPELL_DAMAGE on Forever) from either seal.
    if spellProof == "other" and hitSpell then
        local isJ = hitSpell == 20271 or ns.HolyNamed(hitSpell, ns.SealHitKind(hitSpell)) == "J"
        if isJ then
            local j = state.judgement
            if j and not j.interrupted and j.target == state.target
                and j.record == record and now >= j.at and now - j.at <= K.HIT_LAG_SURE then
                if j.lateBurst then
                    j.explicitHits = (j.explicitHits or 0) + 1
                    j.named = true
                    if j.lateBurst.owned and (not j.lateBurst.dropped or j.lateBurst.droppedAt == now) then
                        Present(j.lateBurst)
                    end
                elseif j.adjacent then
                    j.separate = true
                end
            end
        end
    end
    if spellProof == "consecration" or spellProof == "other" then return end
    if lineKind and spellProof ~= "seal" and record then
        for _, cast in ipairs(record.preCasts or {}) do
            if not HolyResolved(cast, record.target) then record.preCastTainted = true end
        end
    end
    -- During the ground (rather a tick in the card now and then than
    -- no card at all): the first own Holy hit after a tick's CD is that tick and is left out; the
    -- release's card is shown regardless. A missed or reordered tick can make a count one off.
    local tickAt = state.consTickAt
    -- Not in the frame of the player's own swing: the seals' hits come there, a tick's CD-after-hit is
    -- taken out of the burst in OnConsecrationCooldown. Not within SEAL_LAG of a swing either: a late
    -- seal hit can come there; it is counted along instead, the accepted error.
    local inSwing = state.swingAt and now - state.swingAt >= -K.SAME_FRAME and now - state.swingAt <= K.SAME_FRAME
    local nearSwing = state.swingAt and now - state.swingAt >= -K.SAME_FRAME and now - state.swingAt <= K.SEAL_LAG
    if lineKind and spellProof ~= "seal" and tickAt and not inSwing and not nearSwing
        and now - tickAt >= -K.SAME_FRAME and now - tickAt <= K.CONS_TICK then
        state.consTickAt = nil
        if not nearSwing then state.consTarget, state.consTargetAt = state.target, now end
        SealTrace("TICK", "cd-hit")
        return
    end
    -- Eye for an Eye (the cards show with it, like the ground's ticks): its
    -- hit comes in the frame of a critical strike taken. Out of the seals' swing window it is taken
    -- out; within it, it may be a seal's and is counted along, the accepted error.
    if lineKind and spellProof ~= "seal" and not nearSwing and ns.EyeTake and ns.EyeTake(now) then
        SealTrace("EYE", "hit")
        return
    end
    if frame and state.spellTotemSeal then Totem.SpellSealHit(now, frame, amount, Plain(flag) and flag == "CRITICAL", spellProof, hitSpell) end
    if frame and not frame.consOnlyTick and spellProof == nil and record and record.firstBurst and not record.firstBurst.published
        and record.target == state.target
        and (now > record.firstBurst.lastAt + K.BURST_GAP
            or (record.firstBurst.closedBeforeCast and now > record.firstBurst.lastAt)) then
        if not ns.spellMissLines then record.missCoverageLost = true end
        record.lateTargetFrames = record.lateTargetFrames or {}
        local seen
        for _, lf in ipairs(record.lateTargetFrames) do if lf == frame then seen = true; break end end
        if not seen then record.lateTargetFrames[#record.lateTargetFrames + 1] = frame end
    end
    local beatRisk=lineKind and spellProof~="seal" and Consecration.Beat(now)
    local consRisk = (Consecration.Risk(now) or beatRisk or (lineKind and Consecration.Near(now))) and spellProof ~= "seal"
    local lost=state.lostBurst
    if consRisk and lineKind and lost and not lost.published and not lost.consIdentified
        and now>=lost.start and now-lost.start<=K.HIT_LAG_SURE then lost.consRisk=true end
    -- A tick of Consecration: a Holy hit in the frame of no swing and no cast of the player's, a
    -- second after the last such hit. Its line is the player's too, so only its beat tells it. It
    -- went into a burst that was still open (seen in game: 0.27 s after a proc of Command, shown as
    -- copies that were not counted along; 0.17 s after a release, counted as a copy).
    -- Taken for one only on a beat kept twice (two hits before it a second apart each), since one
    -- loose hit can fall a second after another by chance: a release whose swing event trailed its
    -- hits did. Other loose hits between (Retribution Aura) do not break the beat.
    -- The beat counts the hits in the frame of a cast too: the first tick comes with Consecration's.
    -- Older recordings have 233 tick CDs before their hits. Retain
    -- that narrow association only without a known ground cast; a later
    -- recording disproves a general ordering guarantee. During a known cast
    -- neither this interval nor the beat identifies a protected Holy amount.
    -- A positive ordinary spell link can settle its identity in either case.
    if not lineKind and state.consSeen and not Consecration.Active(now) and spellProof ~= "seal" then
        local at = state.consAt
        if at and now - at >= -K.SAME_FRAME and now - at <= K.CONS_LAG then
            state.consAt = nil
            SealTrace("TICK", "cd")
            return
        end
    elseif not lineKind and not state.consSeen and not Consecration.Active(now) and state.swingAt ~= now then
        local loose = state.loose
        local tick = false
        if state.castAt ~= now then
            for i = 1, #loose do
                if math.abs(now - loose[i] - 1) <= K.TICK_SLACK then
                    for j = 1, #loose do
                        if math.abs(loose[i] - loose[j] - 1) <= K.TICK_SLACK then tick = true end
                    end
                end
            end
        end
        -- The last few, oldest out: a fixed ring, nothing made per hit.
        for i = K.LOOSE_KEPT, 2, -1 do loose[i] = loose[i - 1] end
        loose[1] = now
        if tick then
            SealTrace("TICK")
            return
        end
    end
    -- A Holy hit with a swing, and no cast of the player's since: that swing landed (SealSwungBefore).
    local swing = state.swingAt
    if swing and now - swing >= 0 and now - swing <= K.PROC_LAG and not (state.castAt and state.castAt >= swing - K.SAME_FRAME) then
        if state.sealSwing ~= swing then state.sealSwingBefore, state.sealSwing = state.sealSwing, swing end
    end
    local crit = Plain(flag) and flag == "CRITICAL"
    local burst = state.burst
    local hitSeal, sourceSeal
    if spellProof == "seal" and hitSpell and ns.SealHitKind then
        hitSeal = ns.SealHitKind(hitSpell)
        sourceSeal = ns.SealHitSource and ns.SealHitSource(hitSpell)
    end
    local reactiveRisk = lineKind and spellProof ~= "seal" and
        ((state.reactiveHolyUntil and now <= state.reactiveHolyUntil)
        or (ns.ReactiveHolyRisk and ns.ReactiveHolyRisk()))
    -- For /hc check: a Holy Shield cast's window, or what the equipment check named.
    local reactiveWhy = reactiveRisk and ((state.reactiveHolyUntil and now <= state.reactiveHolyUntil) and "hs"
        or (ns.ReactiveHolyWhy and ns.ReactiveHolyWhy())) or nil
    -- The same burst: in its frame, or, with a slow connection, a little later, as long as no
    -- other swing and no cast of the player's came between that it could belong to.
    -- Later hits only alone: in a group, Holy hits on the target are anyone's, and a window
    -- that wide would count other paladins' in. Unless the player's own lines say it is theirs.
    -- A burst that was a tick alone (its CD at its very moment) takes no more hits: the seals' that
    -- follow start their own, and the release is shown.
    local same = burst and not burst.dropped and not burst.published and not burst.onlyTick and (now - burst.start <= K.BURST_GAP
        or (burst.owned and (own or not ns.InGroup()) and now - burst.start <= (own and K.HIT_LAG_SURE or K.HIT_LAG)
            and burst.swing == state.swingAt
            and not (state.castAt and state.castAt > burst.start)))
    -- A burst that began at a cast, before a swing that has come since (even in the same frame): this hit is that swing's,
    -- not the cast's (seen as Holy Strike's hit 12 ms before the swing of a release, whose hits
    -- came 47 ms after it and were counted along with it, Holy Strike's amount among the copies').
    if same and burst.atCast and state.swingAt and state.swingAt >= burst.start and now - state.swingAt <= K.HIT_LAG_SURE then
        same = false
    end
    -- A single instant Holy cast (e.g. Holy Strike +9 ms after swing) that landed cleanly in its own
    -- independently named frame before the swing's seal hits (+31 ms) stays separate from the seals.
    if same and burst.atCast and burst.total == 1 and now > burst.start and record and burst.record == record then
        local priorCast = record.singlePriorCast
        local priorHit = burst.hits[1]
        if priorCast and not priorCast.projectile and not priorCast.area and priorCast.at == burst.start
            and priorHit and priorHit.frame and priorHit.frame.at == burst.start
            and IndependentHolyFrame(priorHit.frame, priorCast.name) then
            same = false
            if burst.release then burst.release.used = false; burst.release = nil end
            burst.dropped = true
            burst.published = true
            ResolveHoly(priorCast, state.target)
            record.castConflict = nil
            record.singlePriorCast = nil
            if record.firstBurst == burst then record.firstBurst = nil end
        end
    end
    -- A cast arriving strictly after a single already-closed named seal frame starts its own burst.
    if same and burst.closedBeforeCast and now > burst.lastAt and state.castAt == now then
        same = false
    end
    -- The last hit and whether it was blocked: a killing hit that is (KillingBlock).
    local blocked = Plain(flag) and flag == "BLOCK_REDUCED"
    if spellProof == "seal" and record and record.target == state.target and record.firstBurst
        and not record.firstBurst.published and now - record.at <= K.HIT_LAG_SURE
        and (not same or burst ~= record.firstBurst) then
        record.explicitLateSeal = true
    end
    if same then
        -- A partly delivered pre-SW batch and a later batch can also be a
        -- ground tick followed by the seals, even if its cast/CD was missed.
        -- Preserve wholly pre-SW bursts; do not merge unidentified halves.
        -- In the player's own ground (rather a tick in the card now and then than
        -- no card) the hit that makes these counts unsure is taken for a tick and left out, instead of
        -- holding the card back: a single hit before the swing, or a hit after the seals' own CDs.
        -- Before the swing a hit is taken out only where the ground is known to hit this target and a
        -- tick was due; otherwise in the ground it is counted along (no hold).
        local ground = Consecration.Active(now) or (state.consAt and now - state.consAt <= 1 + K.HIT_LAG_SURE)
        local onTarget = ground and D.ConsOnTarget(now)
        if lineKind and burst.beforeSwing and not (burst.consIdentified and spellProof=="seal") then
            if onTarget and burst.total == 1 and not burst.tickTaken
                and (Consecration.Risk(burst.start) or Consecration.Near(burst.start)) then
                burst.tickTaken, burst.beforeSwing = true, nil
                burst.total, burst.crit = 0, false
                for i = #burst.hits, 1, -1 do burst.hits[i] = nil end
                SealTrace("TICK", "before-swing")
            elseif not ground then
                burst.countConflict=true
            end
        end
        if lineKind and spellProof~="seal" and burst.record and burst.record.sealClosedHits
            and not burst.extraFrom and not burst.judgement then
            -- After the seals' own CDs closed their hits: in the ground a tick (the recordings: 0 wrong).
            local from, ambiguous = TotemPosition(burst)
            if from or ambiguous then
                -- Admitted solely as a possible totem hit. Recheck its position at publication.
                burst.totemAfterClose = burst.totemAfterClose or burst.total
            elseif ground then
                SealTrace("TICK", "after-seals")
                return
            else
                -- A late totem callback may still account for exactly this one hit.
                burst.countConflict = burst.countConflict and true or burst.total
            end
        end
        if lineKind and spellProof~="seal" and state.procCastAt
            and now>=state.procCastAt and now-state.procCastAt<=K.HIT_LAG_SURE then burst.procCredit=now end
        burst.consRisk = burst.consRisk or consRisk
        burst.reactiveRisk = burst.reactiveRisk or reactiveRisk
        burst.reactiveWhy = burst.reactiveWhy or reactiveWhy
        burst.directRisk = burst.directRisk or (lineKind and state.holyCastAt ~= nil and state.holyCastAt == burst.swing)
        burst.consIdentified = burst.consIdentified and spellProof == "seal"
        burst.unowned = burst.unowned or own ~= true
        burst.total = burst.total + 1
        burst.crit = burst.crit or crit
        burst.lastAt, burst.lastBlocked = now, blocked
        burst.lastSeal = spellProof == "seal"
        if #burst.hits < K.MAX_HITS then
            burst.hits[#burst.hits + 1] = { amount = amount, crit = crit, seal = hitSeal, sourceSeal = sourceSeal,
                frame = frame, order = frame and frame.hits }
        end
        if burst.owned then Present(burst) end
        return
    end
    if burst then Close(burst) end
    if burst and not burst.owned then
        -- Never the player's, so nothing else holds it: its tables serve the next one. In a raid
        -- most Holy hits on the target are other people's, and none of them leaves garbage.
        local hits = burst.hits
        for i = #hits, 2, -1 do hits[i] = nil end
        hits[1].amount, hits[1].crit, hits[1].seal, hits[1].sourceSeal = amount, crit, hitSeal, sourceSeal
        hits[1].frame, hits[1].order = frame, frame and frame.hits
        burst.start, burst.total, burst.crit, burst.dropped = now, 1, crit, nil
    else
        burst = { start = now, total = 1, crit = crit, hits = { { amount = amount, crit = crit, seal = hitSeal,
            sourceSeal = sourceSeal, frame = frame, order = frame and frame.hits } } }
        state.burst = burst
    end
    -- Its first hit was the player's own, by the lines: what comes of it may be later in a group too.
    burst.sure = own == true
    burst.typed = lineKind ~= nil
    burst.consRisk, burst.consIdentified, burst.beforeSwing = consRisk, spellProof == "seal", nil
    -- Keep the observed cast time separate from the ground lifetime. A swing
    -- in its uncertainty window retains that proof requirement for late hits.
    -- Tick/unknown-rank spellcasts conservatively renew this timestamp too.
    local groundAt, swingAt = state.consCastAt, state.swingAt
    burst.inOwnGround = Consecration.Active(now)
    burst.freshGround = groundAt and burst.inOwnGround
        and (now - groundAt <= K.HIT_LAG_SURE
            or (swingAt and swingAt >= groundAt and swingAt - groundAt <= K.HIT_LAG_SURE
                and now >= swingAt and now - swingAt <= K.HIT_LAG_SURE))
    burst.reactiveRisk, burst.reactiveWhy = reactiveRisk, reactiveWhy
    burst.directRisk = lineKind and state.holyCastAt ~= nil and state.holyCastAt == state.swingAt
    burst.countConflict, burst.sourceConflict, burst.procCredit = nil, nil, nil
    burst.tickTaken, burst.onlyTick, burst.tickCandidate, burst.extraBesideTick = nil, nil, nil, nil
    if lineKind and spellProof~="seal" and state.procCastAt and now>=state.procCastAt
        and now-state.procCastAt<=K.HIT_LAG_SURE then burst.procCredit=now end
    burst.unowned = own ~= true
    burst.target = state.target
    -- Consumption outlives both the old target and its publication deadline.
    -- A fresh counted release carries its own inventory and remains eligible;
    -- the uncounted fallback cannot reuse an inventory already given away.
    if next(state.claimedCopies) == nil then
        burst.priorSources = nil
    else
        local snap = state.claimedSnap
        if not snap then
            snap = {}
            for source in pairs(state.claimedCopies) do snap[source] = true end
            state.claimedSnap = snap
        end
        burst.priorSources = snap
    end
    burst.anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()
    burst.record = (state.swingRecord and state.swingRecord.target == state.target) and state.swingRecord or nil
    burst.sealContext = nil
    burst.swing, burst.trailed = state.swingAt, nil
    -- A known Holy cast can arrive late (Judgement: 103 ms in trace-wf-heal-batch).
    -- Mark it only before a later swing has come; that swing then starts its own burst,
    -- even when its timestamp is identical to this hit's (event order still distinguishes them).
    local cast = state.holySpellAt
    local delayedCast = cast and state.castAt == cast and now - cast >= 0 and now - cast <= K.HIT_LAG_SURE
        and not (state.swingAt and state.swingAt >= cast)
    burst.atCast = delayedCast or (state.castAt ~= nil and now - state.castAt <= K.SAME_FRAME and state.swingAt ~= now)
    -- A spell of an instant Holy hit cast after the swing in this frame, before any of its hits.
    burst.castMark = (state.holyCastAt == now and state.swingAt == now) and 0 or nil
    local swingJudgement = state.judgement
    burst.judgement = swingJudgement and swingJudgement.record == burst.record
        and burst.record and swingJudgement.target == burst.target and (
            (swingJudgement.at == now and state.swingAt == now)
            or (swingJudgement.adjacent and now >= swingJudgement.at and now - burst.record.at <= K.HIT_LAG_SURE))
        and swingJudgement or nil
    burst.judgementRemoved = nil
    burst.lastAt, burst.lastBlocked, burst.blockedKill = now, blocked, nil
    burst.lastSeal = spellProof == "seal"
    -- An extra attack told before any hit of its swing: every hit of the burst may be its.
    -- Its swing, or the extra attack's own swing event right after it, where the client sends one.
    burst.totemExtra, burst.totemAfterClose, burst.totemCommand = nil, nil, nil
    if record and record.totemFrom == 0 and not record.totemBurst and now - record.at <= K.HIT_LAG_SURE then
        record.totemBurst, record.totemStart = burst, burst.start
    end
    burst.extraFrom, burst.extraMax = nil, nil
    burst.extraText, burst.extraSwings, burst.extraProcs = nil, nil, nil
    -- Only a burst that begins with that swing: the note is not kept for whatever comes next (in
    -- a first recording with Windfury it took a hit off the release of the swing
    -- after, four seconds on: that swing was still the last when Holy Strike began a burst).
    local extraAt = state.extraAt
    if extraAt and burst.swing and burst.swing - extraAt >= 0 and burst.swing - extraAt <= K.EXTRA_GAP then
        if now - burst.swing <= K.HIT_LAG_SURE then
            burst.extraFrom, burst.extraMax = 0, state.extraN
            -- What each kind of sign told so far goes along: a further sign counts on from there.
            burst.extraText, burst.extraSwings, burst.extraProcs = state.extraText, state.extraSwings, state.extraProcs
        end
        state.extraAt = nil
    end
    local untied = ns.registered and ns.registered.PLAYER_SWING == false
    if untied or Owned(now, state.trigger) or Owned(now, state.triggerBefore) then Own(burst) end
    local j = state.judgement
    if j and j.lateBurst and j.named and not j.result and burst ~= j.lateBurst and burst.atCast
        and burst.record == j.record and burst.target == j.target and j.lateBurst.owned
        and (not j.lateBurst.dropped or j.lateBurst.droppedAt == now) then
        j.result = burst
        Present(j.lateBurst)
    end
end

-- seal: an entry of ns.sealByName when the cast was a seal. isMelee: any other cast, which may own
-- the Holy hit that follows it. proc: false when the cast is known to be the seal being cast, not
-- Command's proc (that has a spell of its own, 20424, under the seal's name).
-- SPELL_UPDATE_COOLDOWN of a seal's hit (Seal of Command 20424, Seal of Righteousness 25736): after
-- a swing, the one the client names first is the one whose hits came first in its frame (in
-- recorded releases: 14 of 14, in both orders). Kept for that swing until its public deadline;
-- it never rewrites a card already published. It names the seal's spell, not its hit:
-- Righteousness is named where the target died before its hit came, so it tells the order,
-- not which seals landed.
-- The event proves a tick context, not the target it hit. The first HIVE
-- recording has fourteen CDs after the UC in its frame and one 103ms before.
-- A pre-swing burst cannot become a release merely because its SW came later.
function D.OnConsecrationCooldown(now)
    -- A real callback away from the predicted phase contradicts that model.
    -- Keep the remaining lifetime conservative; do not realign from a single
    -- possibly delayed/end callback or infer that a missing callback is safe.
    if Consecration.Active(now) and state.consPreciseAt and not Consecration.Risk(now) then
        state.consPreciseAt = nil
    end
    state.consAt, state.consSeen = now, true
    -- The tick's hit already came at this very moment (the CD after it in the same frame; the recordings
    -- never have it later): take that hit back out of the burst. Not in the swing's own frame: the seals'
    -- hits come there, and a tick on another target would take one of theirs (a tick counted along is
    -- the lesser error).
    -- A hit already in this frame is the CD's own; the CD then arms nothing for a
    -- later hit (that was a seal's). Which hit is the tick:
    --  * one before the swing in the swing's own frame: the tick (no seal hit came before its swing in
    --    241 recorded releases, a tick three times);
    --  * within SEAL_LAG of the swing: decided at publication (tickCandidate), when every CD of this
    --    frame is in: with Command's CD in it the hit may be a copy's and stays (counted along);
    --  * later, or with no swing: the tick.
    local open = state.burst
    if open and not open.published and not open.dropped and open.lastAt and math.abs(now - open.lastAt) <= K.SAME_FRAME then
        if open.typed and not open.consIdentified and not open.tickTaken then
            local swing = open.trailed or open.swing
            if open.trailed and now - open.trailed <= K.SAME_FRAME then
                open.tickTaken = true
                table.remove(open.hits, 1)
                open.total = open.total - 1
                -- The swing took this burst for its own (trailing); emptied, it waits for that swing's
                -- hits, which may come a frame later, and is shown only if they do.
                open.swing, open.trailed = open.trailed, nil
                if open.total < 1 then open.total, open.crit = 0, false
                elseif open.owned then Present(open) end
                SealTrace("TICK", "before-swing-frame")
            elseif swing and now - swing <= K.SEAL_LAG then
                local prior = state.consTarget == open.target and state.consTargetAt
                open.tickCandidate = { at = now, index = #open.hits,
                    priorTargetAt = prior and state.consCastAt and prior > state.consCastAt and prior or nil }
                local rec = open.record
                local tf = state.nameFrame
                if rec and rec.firstBurst and rec.firstBurst ~= open
                    and not rec.firstBurst.published
                    and (now > rec.firstBurst.lastAt + K.BURST_GAP
                        or (rec.firstBurst.closedBeforeCast and now > rec.firstBurst.lastAt))
                    and tf and tf.at == now and tf.hits == 1 and not tf.missed and not tf.changedTarget
                    and not tf.has.C and not tf.has.R and not FrameHasOtherName(tf) then
                    tf.consOnlyTick = true
                end
            else
                open.tickTaken = true
                if not open.swing or now - open.swing > K.HIT_LAG_SURE then
                    state.consTarget, state.consTargetAt = state.target, now
                end
                if open.total > 1 then
                    if #open.hits == open.total then
                        open.hits[#open.hits] = nil
                        -- Rattlegore: a separately named seal on the totem attack can precede
                        -- this tick by a whole batch. Remember the surviving hit by identity.
                        local prior = open.hits[#open.hits]
                        if prior and prior.frame and now - prior.frame.at > K.BURST_GAP then
                            open.extraBesideTick = prior
                        end
                    end
                    open.total = open.total - 1
                else
                    open.onlyTick = true
                    local tf = state.nameFrame
                    if tf and tf.at == now and tf.hits == 1 and not tf.missed and not tf.changedTarget
                        and not tf.has.C and not tf.has.R and not FrameHasOtherName(tf) then
                        tf.consOnlyTick = true
                    end
                end
                if open.owned and not open.onlyTick then Present(open) end
                SealTrace("TICK", "cd-after-hit")
            end
        end
    else
        state.consTickAt = now
    end
    -- Even without a cast this independently proves a ground-tick context.
    -- It may be the last tick/end, so never manufacture eight more seconds.
    local function mark(b)
        if b and (b.typed or b.beforeSwing) and not b.published and not b.consIdentified
            and now >= b.start-Consecration.margin and now-b.start <= K.HIT_LAG_SURE then b.consRisk = true end
    end
    mark(state.burst); mark(state.lostBurst)
end

-- A critical strike taken, reported after Eye for an Eye's hit in its frame (Events.lua): that hit
-- leaves the open burst if it lies out of the seals' swing window. True where one was taken out.
function D.OnEyeStrike(now)
    local cast = state.spellTotemSeal
    if cast and cast.hit and cast.hit.frame.at == now then cast.ambiguous = true end
    local open = state.burst
    if not (open and open.typed and not open.published and not open.dropped and not open.onlyTick
        and not open.consIdentified and open.lastAt and math.abs(now - open.lastAt) <= K.SAME_FRAME
        and open.total >= 1 and not open.lastSeal) then return false end
    -- No swing known yet (its event can trail its hits): the hit may be a seal's, it stays.
    local swing = open.trailed or open.swing
    if not swing or (open.lastAt - swing >= -K.SAME_FRAME and open.lastAt - swing <= K.SEAL_LAG) then return false end
    if open.total > 1 then
        if #open.hits == open.total then open.hits[#open.hits] = nil end
        open.total = open.total - 1
        open.crit = false
        for _, hit in ipairs(open.hits) do open.crit = open.crit or hit.crit end
    else
        open.onlyTick = true
    end
    if open.owned and not open.onlyTick then Present(open) end
    SealTrace("EYE", "after-hit")
    return true
end

-- For /hc check: the seal up and the one before, as the addon knows them, and the stored
-- copies it counts. Spell names only, never a unit's.
local function SealWord(seal)
    if type(seal) ~= "table" then return "none" end
    local name = Plain(seal.name) and type(seal.name) == "string" and seal.name or "?"
    return (name:gsub("^Seal of the ", ""):gsub("^Seal of ", ""):gsub(" ", ""))
end
function D.CheckSeal()
    local stack = state.stack or {}
    local stored = type(stack.times) == "table" and #stack.times or 0
    return "Seal up=" .. SealWord(state.seal) .. (state.sealSure and "" or "?")
        .. " before=" .. SealWord(state.sealBefore) .. (state.beforeSure and "" or "?")
        .. " stored=" .. stored .. (stack.seal and ("x" .. SealWord(stack.seal)) or "")
end
function D.CheckHolds()
    local parts = {}
    for _, why in ipairs(K.SEAL_HOLDS) do
        local n = check.holds[why] or 0
        if n > 0 then parts[#parts + 1] = why:gsub(" ", "-") .. "=" .. n end
    end
    return #parts > 0 and table.concat(parts, " ") or "none"
end

-- For the tests: what was named first after the last swing.
function D.SealNamed()
    if state.cdSwing and state.cdSwing == state.swingAt then return state.cdFirst end
end

-- which: "C" or "R" (Events.lua, SealHit: by spell, a rank's by its name).
function D.OnSealCooldown(now, which)
    -- The record: a seal's cooldown callback, its family only (cC, cR; /hc check: which
    -- of a release's hits was taken for Command's is decided by these callbacks' order).
    if which then RecNote(now, which == "C" and "cC" or which == "R" and "cR" or "c", (which ~= "C" and which ~= "R") and which or nil) end
    if which == "C" and not ns.wfAmounts then
        Totem.AddStamp(state.target, "cmdCdAts", now)
    end
    if which and which:find("C", 1, true) and state.swingRecord then
        local rec = state.swingRecord
        rec.commandCdFirst, rec.commandCdLast = rec.commandCdFirst or now, now
    end
    local frame = state.nameFrame
    if which then
        local cdFrame = (frame and frame.at == now) and frame or false
        local cur = state.swingRecord
        local rel = state.release
        for _, p in ipairs(state.sealPending) do
            local rec = p.record
            if rec and rec.firstBurst == p and not p.published and rec.target ~= state.target
                and (rec.sealClosedHits or p.aliveAfterClose)
                and now - rec.at >= -K.SAME_FRAME and now - rec.at <= K.HIT_LAG_SURE
                and now > p.lastAt + K.BURST_GAP
                and rec.lateTargetFrames then
                local coveredByNewSwing = cdFrame and rec.lostAt and now > rec.lostAt
                    and cur and cur ~= rec and cur.target == state.target
                    and FrameHasUncoveredSealHit(cdFrame)
                    and ((which == "R" and ((state.seal and state.seal.always)
                        or (rel and rel.record == cur and rel.seal and rel.seal.always)))
                        or (which == "C" and (state.commandProcAt == cur.at
                            or (rel and rel.record == cur and rel.seal and rel.seal.chance))))
                if not coveredByNewSwing then
                    if cdFrame then
                        rec.latePostTabCds = rec.latePostTabCds or {}
                        rec.latePostTabCds[#rec.latePostTabCds + 1] = cdFrame
                    else
                        rec.lateSealCds = true
                    end
                end
            end
        end
    end
    local swing = state.swingAt
    if not (which and swing) or now - swing < -K.SAME_FRAME or now - swing > K.HIT_LAG_SURE then return end
    local record = state.swingRecord
    local first = record and record.firstBurst
    if record and record.target ~= state.target and record.lostAt ~= now then return end
    if record and (record.target == state.target or record.lostAt == now) and frame and frame.at == now and frame.hits > 0 then
        if frame.sealRecord ~= record or frame.sealNamedHits ~= frame.hits then
            frame.sealRecord, frame.sealNamedHits = record, frame.hits
            frame.firstSeal, frame.bothSeals = which, false
        elseif which ~= frame.firstSeal then
            frame.bothSeals = true
        end
    end
    HolyNamed(now, which)
    local pending = state.burst or state.lostBurst
    if first and not first.published and record.target == state.target
        and (record.sealClosedHits or first.aliveAfterClose)
        and now > first.lastAt + K.BURST_GAP then
        record.lateSealCds = true
    end
    if record and pending and pending.record == record and pending.total >= 2 then
        local c, r
        for _, name in ipairs(record.holyOrder or {}) do
            c = c or name == "C"; r = r or name == "R"
        end
        -- Two named seal groups following their observed hits close this
        -- batch. A further untyped Holy amount is not another copy by mere
        -- adjacency. Early CDs before the hits do not close a future batch.
        if c and r then
            record.sealClosedHits = pending.total
            ScheduleAliveCheck(pending)
        end
    elseif record and pending and pending.record == record and pending.total == 1
        and record.holyOrder and #record.holyOrder == 1 and (
            (record.holyOrder[1] == "R" and not pending.proc and pending.payload and pending.payload.command == 0)
            or (record.holyOrder[1] == "C" and pending.proc and not pending.release
                and pending.payloadValid and pending.payload and pending.payload.lone and pending.payload.command == 1)
        ) then
        ScheduleAliveCheck(pending)
    end
    if pending and pending.owned and pending.judgement and pending.record == record
        and (not pending.dropped or pending.droppedAt == now) then Present(pending) end
    if which == "C" and pending and pending.owned and pending.payload and pending.proc
        and state.procAvoided and state.procAvoided <= now and pending.target == state.target
        and now - pending.start <= K.HIT_LAG_SURE
        and (not pending.dropped or pending.droppedAt == now) then Present(pending) end
    if record and record.sealFirst then return end
    if record then
        record.sealFirst, record.sealFirstBeforeHits = which, not record.hitContext
    end
    state.cdSwing, state.cdFirst = swing, which
    -- The swing's burst: still open, or ended by the change of target when the release killed it
    -- in this frame (the target can change before the event comes).
    local burst = state.burst
    if not burst then
        burst = state.lostBurst
        if not (burst and burst.droppedAt == now) then return end
    elseif burst.dropped then
        return
    end
    if burst.owned and burst.payload and not burst.published and burst.record == record
        and (burst.trailed or burst.swing) == swing then
        -- The CD changes order only. Reclassifying against the current seal
        -- after a same-frame target change/cast would rewrite the old batch.
        burst.payload.restFirst, burst.payload.ownFirst = which == "R", which == "C"
    end
end

function D.OnJudgementCooldown(now)
    local cast = state.judgement
    local liveCast = cast and cast.target == state.target and cast.record == state.swingRecord
        and now >= cast.at and now - cast.at <= K.HIT_LAG_SURE
    if not liveCast then
        local pk = state.pendingKillJudgement
        if pk and pk.lateBurst and (pk.pendingKillResult or pk.pendingKillRange)
            and pk.target ~= state.target and pk.record and pk.record.targetDead == true
            and not pk.interrupted and not pk.avoided
            and now >= pk.at and now - pk.at <= K.HIT_LAG_SURE then
            pk.named = true
            if pk.pendingKillResult then
                pk.result = pk.pendingKillResult
                local jf = pk.result.hits and pk.result.hits[1] and pk.result.hits[1].frame
                if jf and not jf.has.J then
                    jf.has.J = true
                    jf.names[#jf.names + 1] = "J"
                end
            end
            pk.pendingKillResult, pk.pendingKillRange = nil, nil
            pk.settledOnKill = true
            state.pendingKillJudgement = nil
            HolyNamed(now, "J", pk.record)
            if pk.lateBurst.owned and not pk.lateBurst.published then
                Present(pk.lateBurst, true)
            end
        end
        return
    end
    cast.named = true
    HolyNamed(now, "J")
    local burst = state.burst
    if cast.lateBurst and burst ~= cast.lateBurst then
        cast.result = burst
        Present(cast.lateBurst)
    end
    if burst and burst.owned and not burst.dropped and burst.judgement == cast then Present(burst) end
end

-- holyHit: a spell of the player's whose own Holy hit comes at once (Holy Strike, Judgement, ...;
-- Events.lua, by its name): cast after the swing event in that swing's frame, its hit may stand
-- among the copies the swing set off (Classify, holyCastAt).
function D.OnSpellcast(now, seal, isMelee, proc, holyHit, judgement, spellID, projectile, area, totemTrigger)
    if seal then
        if proc ~= true then state.sealCastAt = now end
        -- A Command proc can belong to discharged copies. It cannot replace
        -- an explicitly observed active seal with an inferred one.
        if state.seal ~= seal and not (proc == true and state.sealSure) then
            state.recastSwing = nil
            state.provenSeal, state.provenCopies = nil, 0
            state.sealBefore, state.seal, state.sealAt = state.seal, seal, now
            local record = state.swingRecord
            if ns.sealClass and record and not record.hitContext and record.target == state.target
                and now - record.at >= 0 and now - record.at <= K.WF_TAIL then
                -- Echo and cast callbacks may arrive in either order. An
                -- unmatched Echo remains only a candidate until this cast
                -- corroborates it; it never displaces an already matched one.
                if proc ~= true and not record.echo and record.echoCandidates
                    and record.echoCandidates[seal.echo] then
                    record.echo = seal.echo
                    ConfirmCopy(record.at)
                end
                if state.attackAt == now and (not record.extra or record.counted) then
                    record.recounted = true
                    AttackAgain(record.at)
                elseif proc ~= true then
                    record.recast = seal
                    if now - record.at > K.SAME_FRAME then record.recastLate = true end
                    if not record.counted and record.echo and record.echo == seal.echo then
                        Attack(record.at, seal)
                        record.recounted = true
                        if record.recastLate then record.lateRecast = true end
                    end
                    EchoRecount(record)
                    if record.recastLate and record.recounted then record.lateRecast = true end
                end
            end
            -- Known by its cast or its aura, or only guessed from Command's proc (its cast went
            -- unseen): then the copies were counted under another seal (Uncounted).
            state.beforeSure, state.sealSure, state.recast = state.sealSure, proc ~= true, false
        elseif proc ~= true then
            -- The seal that is up cast again: what is up may not be what the addon took for it
            -- and so may the copies stored (Uncounted).
            state.recast, state.sealSure = true, true
            state.recastSwing = nil
        end
        if seal.chance and proc ~= false then
            -- A second proc of Command with one swing: one swing procs it once, so this is an
            -- extra attack's (none in the recordings, in some 190 procs). Its hit follows it.
            local swing = state.swingAt
            if proc == true then
                state.commandProcAt = now
                local rec = state.swingRecord
                if rec and rec.target == state.target then
                    local landed = rec.totemCommandAt
                    if not landed or (not rec.totemProcAt and now >= landed and now - landed <= K.PROC_LAG) then
                        rec.totemProcAt = now
                    end
                end
                if not ns.wfAmounts then Totem.AddStamp(state.target, "cmdProcAts", now) end
            end
            if proc == true and state.seal == seal and swing and now - swing >= 0 and now - swing <= K.PROC_LAG then
                if state.commandSwing == swing then ExtraAttack(swing, 1, "SP2") end
                state.commandSwing = swing
            end
            state.commandCast = now
            CommandProc(now)
        end
    elseif isMelee then
        state.castAt = now
        -- Only a separate Holy attack can supply both a known trigger and its
        -- own earlier damage. A second manual spell invalidates an open sequence,
        -- but once the extra seal hit is already captured (> BURST_GAP ago) a later
        -- manual cast (e.g. Hammer of Wrath at +325 ms) must not abort its card.
        local prevTotemSeal = state.spellTotemSeal
        if prevTotemSeal then
            if prevTotemSeal.hit and prevTotemSeal.hit.frame
                and now > prevTotemSeal.hit.frame.at + K.BURST_GAP then
                prevTotemSeal.lateKept = true
                prevTotemSeal.lateKeptAt = prevTotemSeal.lateKeptAt or now
            else
                prevTotemSeal.superseded = true
            end
        end
        state.spellTotemSeal = nil
        if totemTrigger then
            state.totemCastAt = now
            state.totemCastAnchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()
            if not ns.wfAmounts then Totem.RecordTrigger(now, state.target, judgement and 20271 or spellID) end
            local active = state.seal
            if holyHit and active and (active.chance or active.always) and ns.AllSealsOn and ns.AllSealsOn()
                and state.sealSure and state.sealCastAt and now - state.sealCastAt < K.SEAL_TIME - K.SEAL_SLACK
                and (not state.swingAt or now - state.swingAt > K.LINK_BEFORE) then
                local name = judgement and "J" or ns.HolyNamed(spellID, false)
                if name then
                    local priorUntil = state.projectileOverflow
                    for _, prior in ipairs(state.pendingHolyCasts) do
                        if PendingHoly(prior, now) and not HolyResolved(prior, state.target) then
                            priorUntil = math.max(priorUntil or 0, prior.at + (prior.projectile or 0) + K.HIT_LAG_SURE)
                        end
                    end
                    state.spellTotemSeal = { at = now, target = state.target, swing = state.swingAt, seal = active,
                        sealCast = state.sealCastAt, name = name, anchor = state.totemCastAnchor, priorUntil = priorUntil }
                end
            end
        end
        -- WinCast and the paladin reader see the same cast. Do not re-arm
        -- the physical veto for a known utility cast (e.g. WotF), or for
        -- Goblin Sapper Charge, which hits with Fire. Preserve earlier
        -- physical vetoes and the independent Holy/seal checks below.
        local nonPhysical = ns.sealClass and Plain(spellID) and type(spellID) == "number"
            and (K.NON_PHYS_CASTS[spellID] or spellID == 13241)
        if holyHit == nil and not nonPhysical then state.castLineAt, state.castLineHit = now, false end
        local newHolyCast
        if ns.sealClass and (holyHit or holyHit == nil) then
            local casts = state.pendingHolyCasts
            for i = #casts, 1, -1 do
                if not PendingHoly(casts[i], now) then table.remove(casts, i) end
            end
            if #casts >= 8 then
                local removed = table.remove(casts, 1)
                if removed.projectile then
                    state.projectileOverflow = math.max(state.projectileOverflow or 0,
                        removed.at + removed.projectile + K.HIT_LAG_SURE)
                end
                state.castOverflowAt = now
            end
            local cast = { at=now, id=judgement and 20271 or spellID,
                name=holyHit and spellID and ns.HolyNamed(spellID), projectile=projectile, area=area, target=state.target,
                melee=totemTrigger and not judgement }
            if cast.name and not (projectile or area or judgement) then cast.frame = NameFrame(now) end
            casts[#casts + 1] = cast
            newHolyCast = cast
            local record = state.swingRecord
            if holyHit and record and record.target == state.target and record.firstBurst
                and not record.firstBurst.published and now > record.firstBurst.lastAt + K.BURST_GAP
                and now - record.at <= K.HIT_LAG_SURE then
                if not ns.spellMissLines then record.missCoverageLost = true end
                record.lateCasts = record.lateCasts or {}
                record.lateCasts[#record.lateCasts + 1] = cast
            end
        end
        local record = state.swingRecord
        -- Own Holy casts and unidentified casts can account for a later Holy
        -- amount throughout the open window, not just at the swing timestamp.
        -- Judgement has its own positive separation contract below.
        if (holyHit or holyHit == nil) and not judgement and record and record.target == state.target
            and now >= record.at and now - record.at <= K.HIT_LAG_SURE then
            local previous = state.burst
            if previous and previous ~= record.firstBurst and record.firstBurst and not record.firstBurst.published
                and (previous.onlyTick or (previous.total == 1 and previous.hits[1]
                    and IsConsOnlyTickFrame(previous.hits[1].frame))) then
                previous = record.firstBurst
            end
            local order = record.holyOrder
            if not record.castConflict and newHolyCast and newHolyCast.melee and newHolyCast.name
                and previous and previous.record == record and previous.owned and previous.typed
                and previous.proc == now and previous.total == 1 and previous.lastAt == now
                and not (previous.published or previous.atCast or previous.release or previous.directRisk) then
                previous.afterCommand = newHolyCast
            end
            if not record.castConflict and previous and previous.record == record and previous.owned
                and not previous.published and now == record.at and previous.lastAt == now then
                previous.beforeConflictingCast = { hits=previous.total, lastAt=previous.lastAt }
            end
            -- Do not revoke a completed, named seal group merely because a
            -- different spell is cast later. In particular one Righteousness
            -- hit, named R with no Command name, can be a legitimate 0/3.
            -- A partial C-only group cannot certify that same split. Further
            -- seal names or hits before publication invalidate this snapshot.
            local closeSingle = holyHit and not (projectile or area) and previous and not previous.release
                and previous.total == 1 and previous.lastAt < now and now <= previous.lastAt + K.BURST_GAP
                and previous.hits[1] and previous.hits[1].frame
                and (IndependentHolyFrame(previous.hits[1].frame, "C") or IndependentHolyFrame(previous.hits[1].frame, "R"))
            if not record.castConflict and previous and previous.record == record and previous.owned
                and not previous.published and order
                and (previous.lastAt < now - K.BURST_GAP or closeSingle) then
                local closed, canSurvive = Consecration.ClosedSealShape(previous, record)
                if closed then
                    previous.closedBeforeCast = { hits=previous.total, names=#order, lastAt=previous.lastAt }
                    if canSurvive then MarkSurvived(now, previous) end
                    if closeSingle and newHolyCast and record.firstBurst == previous then
                        newHolyCast.requireNamed = true
                        if not ns.spellMissLines then record.missCoverageLost = true end
                        record.lateCasts = record.lateCasts or {}
                        record.lateCasts[#record.lateCasts + 1] = newHolyCast
                    end
                end
            elseif not record.castConflict and newHolyCast and holyHit and not (projectile or area)
                and (not previous or previous.record ~= record) and now > record.at then
                record.singlePriorCast = newHolyCast
            else
                record.singlePriorCast = nil
            end
            record.castConflict = true
        end
        if state.judgement and now == state.judgement.at
            and state.judgement.target == state.target and not state.judgement.settledOnKill then
            state.judgement.ambiguous, state.judgement.interrupted = true, true
        end
        if holyHit then state.holySpellAt = now end
        local burst = state.burst
        local pending = burst and burst.owned and not burst.published and burst.target == state.target
            and now >= burst.start and now <= burst.start + (burst.sure and K.HIT_LAG_SURE or K.HIT_LAG)
        -- Independently rounded client timestamps can straddle the exact 20 ms deadline.
        local adjacentJudgement = judgement and not pending and record and record.target == state.target
            and now > record.at and now <= record.at + K.SAME_FRAME + 1e-6
        if holyHit and (state.swingAt == now or (judgement and (pending or adjacentJudgement))) then
            state.holyCastAt = now
            if pending then burst.castMark = burst.total end
            if judgement then
                local swingRec = (state.swingRecord and state.swingRecord.target == state.target) and state.swingRecord or nil
                local cast = { at=now, record=pending and burst.record or swingRec, target=state.target,
                    mark=pending and burst.total or 0, ambiguous=pending and now ~= burst.swing or nil,
                    adjacent=adjacentJudgement or nil }
                state.judgement = cast
                if pending then
                    local order = burst.record and burst.record.holyOrder
                    local onlyR = order and #order == 1 and order[1] == "R" and burst.total == 1
                        and not burst.proc and burst.payload and burst.payload.command == 0
                    local onlyC = order and #order == 1 and order[1] == "C" and burst.total == 1
                        and burst.proc and not burst.release and burst.payloadValid
                        and burst.payload and burst.payload.lone and burst.payload.command == 1
                        and IndependentHolyFrame(burst.hits[1].frame, "C")
                    local closedShape = burst.record and (Consecration.ClosedHitsMatch(burst, burst.record) or onlyR or onlyC)
                        and burst.lastAt < now - K.BURST_GAP
                    if closedShape then
                        cast.lateBurst = burst
                        cast.onlyR, cast.onlyC = onlyR or nil, onlyC or nil
                        MarkSurvived(now, burst)
                    end
                    burst.judgement = cast
                    Present(burst) -- invalidate the pending payload without moving its deadline
                end
            end
        end
        Trigger(now)
    end
end

function D.OnTargetChanged()
    local oldTarget, now = state.target, ns.Now()
    if state.nameFrame and state.nameFrame.at == now then state.nameFrame.changedTarget = true end
    local oldTriggerAt = math.max(state.mainTriggerAt or 0, state.totemCastAt or 0)
    if oldTriggerAt == 0 then oldTriggerAt = nil end
    local oldAnchor = (state.wf and state.wf.target == oldTarget and state.wf.payload and state.wf.payload.anchor)
        or state.totemCastAnchor
        or (state.hands[0] and state.hands[0].target == oldTarget and state.hands[0].anchor)
        or (state.swingRecord and state.swingRecord.target == oldTarget and state.swingRecord.anchor)
        or nil
    state.sealTotemAt, state.totemMissAt = nil, nil
    state.physDisplacedAt, state.physDisplacedTarget = nil, nil
    state.commandProcAt, state.totemCastAt, state.totemCastAnchor, state.totemCastUsedAt = nil, nil, nil, nil
    state.totemExtraUsedAt, state.mainTriggerAt, state.lastLooseAt, state.lastLooseTriggerAt = nil, nil, nil, nil
    local loose = state.pendingLoose
    state.pendingLoose = nil
    if loose then loose.onTargetChanged() end
    local trigger = state.totemTrigger
    if trigger and trigger.wf then
        local allowFree = trigger.extra == nil or trigger.extraAnnounced == true
            or HasSpellCandidate(trigger.target, trigger.at, K.TYPED_TAIL)
        local extraOwn = trigger.extraAnnounced == true and trigger.extra ~= nil and trigger.extra.line ~= nil
        Totem.Resolve(trigger.at, trigger.wf, trigger.target, trigger.logProof, K.TYPED_TAIL, true,
            not allowFree, false, extraOwn)
    end
    Totem.MarkAway(oldTarget, now)
    if state.wf and state.wf.target == oldTarget and state.wf.totemResolved
        and now - state.wf.at <= K.HIT_LAG_SURE then
        state.wf.payload.away = true
    end
    state.prevTarget, state.prevTargetAt, state.prevTargetAnchor, state.prevTriggerAt = oldTarget, now, oldAnchor, oldTriggerAt
    state.targetDeathAt = nil
    state.totemTrigger = nil
    -- Cooldowns can also name an effect whose target died before it could hit.
    -- At target loss Judgement cannot take a surviving seal amount by order alone.
    local judge = state.judgement
    if judge and judge.lateBurst and judge.target == oldTarget
        and judge.record and judge.record.targetDead == true and not judge.interrupted and not judge.avoided then
        if LaterJudgementSeparate(judge.lateBurst) then
            judge.settledOnKill = true
        elseif not judge.result and not judge.explicitHits and judge.rangeHits == 1
            and state.burst == judge.lateBurst and not judge.named then
            judge.pendingKillRange = true
            judge.killedAtLoss = now
            state.pendingKillJudgement = judge
        elseif not judge.result and not judge.explicitHits and not judge.rangeHits
            and state.burst and state.burst ~= judge.lateBurst and state.burst.target == oldTarget
            and state.burst.record == judge.record and state.burst.atCast
            and state.burst.start >= judge.at and state.burst.start - judge.at <= K.HIT_LAG_SURE
            and state.burst.total == 1 and state.burst.sure and state.burst.typed
            and not state.burst.unowned and not state.burst.extraFrom
            and not state.burst.consRisk and not state.burst.sourceConflict
            and not state.burst.countConflict then
            judge.pendingKillResult = state.burst
            judge.killedAtLoss = now
            state.pendingKillJudgement = judge
        end
    end
    if state.judgement then state.judgement.ambiguous = true end
    -- Whatever the lines' state: a missed extra attack's awaited result is lost with its target,
    -- and a message about it must not stand at the next one.
    state.endedMain = state.hands[0]
    -- Several timers can still own this target. Closing just state.burst
    -- loses the earlier root as soon as an extra/spell starts a newer group.
    -- Do not query UnitIsDead here: the API already describes the new target.
    for _, pending in ipairs(state.sealPending) do
        if pending.target == oldTarget then
            if pending.record and pending.record.targetDead == true and pending.aliveAfterClose
                and state.swingRecord == pending.record then
                pending.settledOnKill = true
            end
            pending.targetLost, pending.droppedAt = true, now
            if pending.record then pending.record.lostAt = now end
        end
    end
    state.target = {}
    state.trigger, state.triggerBefore = nil, nil
    state.hands, state.weaponWait, state.weaponBatch, state.weaponProbe = {}, nil, nil, nil
    state.mainAt, state.mainDuration, state.windfuryAt = nil, nil, nil
    state.wfCdSwing, state.cdAt = nil, nil
    if state.wfAwait then state.wfAwait.lost = true end
    -- These results are unit-target events with no usable identity. Once the target changes,
    -- neither an outstanding swing nor the old target's last result may claim a new hit.
    -- Seal copies are carried by the player and deliberately survive this invalidation.
    state.pending, state.extra, state.landed = {}, {}, {}
    state.resultAt, state.resultSwing, state.strikes = nil, nil, nil
    state.wfHeldAt, state.wfHeldLines = nil, nil
    state.cdWait, state.weaponCdAt, state.totemCdAt = nil, nil, nil
    -- Target loss does not establish that the swing landed or consumed copies.
    if state.swingRecord and state.swingRecord.target == oldTarget then
        local record, times = state.swingRecord, state.stack.times
        record.lostAt = now
        -- Losing the result also loses the fallback proof for a provisional
        -- copy, even with a valid log. Keep confirmed copies untouched, and
        -- let a permitted same-frame Echo settle this record afterwards.
        if not record.copyLanded and times.soundProof then
            for i, proof in ipairs(times.soundProof) do
                if proof == record then
                    if not times.proof then
                        times.proof = {}
                        for j=1,#times do times.proof[j] = true end
                    end
                    times.proof[i] = record
                end
            end
        end
    end
    local b = state.burst
    if b then b.targetLost = true end
    if state.burst then
        Close(state.burst)   -- logged before it goes: a release the target died of is in the trace too
        state.burst.dropped, state.burst.droppedAt = true, ns.Now()
        -- Kept to the end of its frame: hits the target died of may have come by their lines alone.
        state.lostBurst = state.burst
        state.burst = nil
    end
end

function D.ObserveTargetDeath()
    local now = ns.Now()
    ObserveTargetDeath(state.swingRecord)
    for _, pending in ipairs(state.sealPending) do
        ObserveTargetDeath(pending.record)
        MarkSurvived(now, pending)
    end
end

-- The window ----------------------------------------------------------------------------------
-- The player's own lines from a main hand swing to WF_TAIL after it (ns.winOn: Events.lua hands
-- every event in it on, in the order it came). Measured in game (recordings),
-- within one frame:
--   the swing's own line comes right after the swing event, its hit later with the animation;
--   a spell's line comes right before its hit on the target;
--   a Shadow hit of the player's heals the player too (Touch of the Grave): the heal's line comes
--     after it, right after it, behind the next hit, or a frame later;
--   the white line is the player's killing blow (PARTY_KILL, a highlighted event: grey × 1.5). A
--     spell's killing blow comes right after it, a swing's right before it, and nothing of the
--     target comes after the killing blow (at every release a target died of, the killing hit
--     came, and no hit or line after it);
--   those historical "My actions" recordings had no miss or Retribution Aura lines.
-- These timing observations do not establish an event's type or ownership.
-- Public amounts require the HIVE event-color proof supplied by Events.lua.
-- MSBT's records add Windfury's: the extra attacks' lines in the swing's frame or up to a tenth of a
-- second later, with no hit right after them (their hits come with the animation).
-- Recordings with Windfury Totem (a paladin in a group, 19 procs) add:
--   the extra attack has a swing event of its own, 27 to 42 ms after the swing's and a frame
--     later, and its line comes right after that event (17 of 19, the other two missed and
--     have none), as a swing's own does;
--   a heal's line comes right after the heal on the player (104 of 104 in three recordings), a
--     frame after the Shadow hit it came of;
--   a spell's line and its hit are never apart: in some 1300 of them not one had another event
--     between, while a hit that only happens to follow a line can have (the extra
--     attack's line, a cooldown event, a blow of someone else's).

-- What came before belongs to its own frame.
local function Step(now)
    if win.lastAt ~= now then win.last = nil end
    if win.prevAt ~= now then win.prev = nil end
    if win.after == "next" and win.afterAt ~= now then win.after = true end
end

local function Note(now, code)
    if not (win.at and now - win.at <= WindowTail() and ns.db.trace) or win.seqN >= K.WIN_SEQ then return end
    win.seqN = win.seqN + 1
    win.seq[win.seqN] = code
end

-- An entry of the window: a line with its text, or a Shadow hit (no text). nil past the window.
local function Enter(now, text, kind, event)
    if not (win.at and now - win.at <= WindowTail()) then return nil end
    if win.n >= K.WIN_LINES then win.overflow = true; return nil end
    local i = win.n + 1
    win.n = i
    win.text[i], win.time[i], win.kind[i] = text, now, kind
    win.event[i] = event
    win.healBefore[i] = nil
    win.phys[i], win.ownCast[i], win.late[i] = nil, nil, nil
    return i
end

-- Why a confirmed Windfury Totem proc has no amount, where the client tells it for certain
-- (the place should not stay empty). "nohit": the extra swing came and no
-- own line followed it in its frame, while the swing's own line shows the lines were coming: it
-- was dodged, parried or missed. Which of these the client does not tell for certain: the
-- target's avoided result comes late or not at all, and in a group may be anyone's (seen as the
-- server's dodge, a parry 0.5 s later on the target). "died": a readable death event matched this
-- target and no extra swing came. A kill color or target change alone proves neither fact.
-- A shaman's window: Windfury Weapon on the main hand, and its own event in the window where the
-- client has ever sent it (WeaponWindow).
local function WeaponWindow()
    return ns.wfAmounts and ns.WeaponImbued() and (win.weaponCd or not state.cdSeen) or false
end

local function WindowReason(at)
    if not (win.wfConfirmed or (ns.wfAmounts and win.weaponCd and WeaponWindow())) then return nil end
    local main = win.n > 0 and win.time[1] == at and win.kind[1] == "swing"
    if win.typed then
        main = false
        for i = 1, win.n do
            if win.time[i] == at and win.kind[i] == "swing" and win.event[i] == "SWING_DAMAGE" then main = true end
        end
        if win.extraAt and win.specialCastAt == win.extraAt then return nil end
    end
    if win.extras == 1 and win.extraHeard == false and main and not ns.swingMissLines then
        return "nohit"
    end
    -- A source-colored kill may concern another mob. Only a normal death
    -- event already matched to this target can explain its missing extra.
    if win.extras == 0 and win.targetDead then return "died" end
    return nil
end

-- README client captures: a landed extra's line is in its swing frame; its
-- UNIT_COMBAT result is delayed and cannot name a group member's miss reliably.
-- Inspect only once that entire frame has arrived. SPELL_DAMAGE / next-swing
-- casts veto nohit even when their amount cannot be assigned.
local function SpellMiss(event)
    if not event then return nil end
    local r = K.SPELL_MISS_REASON[event]
    if r then return r end
    return event:match("^SPELL_MISSED_(%u+)$")
end

-- A typed miss proves whose action failed. A spell subtype belongs to the
-- extra only with its next-swing cast and exactly one spell result in that frame.
local function ExtraMiss()
    if not win.extraAt or win.typedExtraBad then return nil end
    local white, spells, missed = false, 0, nil
    for i=1,win.n do
        if win.time[i] == win.extraAt then
            local event = win.event[i]
            if event == "SWING_DAMAGE" and win.kind[i] == "extra" then return nil end
            if event == "SWING_MISSED" and win.kind[i] == "extra" then white = true end
            if event == "SPELL_DAMAGE" or SpellMiss(event) then
                spells = spells + 1; missed = SpellMiss(event)
            end
        end
    end
    if white then return "avoided" end
    if spells == 1 and missed and win.specialCastAt == win.extraAt and win.otherCastAt ~= win.extraAt then return missed end
end

function TypedMiss(token)
    if not token or token.owner ~= state or win.token ~= token or token.finished or token.target ~= state.target
        or not (ns.wfLinesOn and win.typed and win.wfConfirmed) or ns.Now() <= (win.extraAt or ns.Now()) then return end
    if token.logProof and not ns.LogProofValid(token.logProof) then return end
    local wf = token.wf
    local explicit = ExtraMiss()
    if (not explicit and WindowReason(token.at) ~= "nohit") or not wf
        or wf.totemResolved or wf.shamanPending or wf.payload.lines or wf.payload.reason then return end
    -- When an announced white extra attack (e.g. HoJ) missed, keep that white miss separate
    -- from a Windfury Totem spell hit in the same swing window: resolve or wait for Totem until
    -- HIT_LAG_SURE (or WEAPON_TAIL for Shamans), even if the Totem spell line arrives a frame
    -- after callback 10610.
    -- A typed SWING_MISSED and a physical spell can share a frame even
    -- without an extra-attack announcement. Let the spell settle first.
    local spell = not ns.wfAmounts and explicit == "avoided"
        and HasSpellCandidate(token.target, token.at, WindowTail())
    if spell or (token.extraAnnounced and (explicit == "avoided" or (not explicit and win.extraWhiteSeen))) then
        if not ns.wfAmounts then
            if Totem.Resolve(token.at, wf, token.target, token.logProof, WindowTail(), token.away, false, false,
                token.extraAnnounced) then
                token.finished = true
                return
            end
            local waitUntil = token.at + K.HIT_LAG_SURE + 0.001
            if ns.Now() < waitUntil then
                if not token.missPending then
                    token.missPending = true
                    ns.After(math.max(0.001, waitUntil - ns.Now()), function() TypedMiss(token) end)
                end
                return
            end
            if wf.totemResolved or wf.payload.lines or wf.payload.reason then
                token.finished = true
                return
            end
        elseif wf.family == "totem" then
            local waitUntil = token.at + K.WEAPON_TAIL + 0.02
            if ns.Now() < waitUntil then
                if not token.missPending then
                    token.missPending = true
                    ns.After(math.max(0.001, waitUntil - ns.Now()), function() TypedMiss(token) end)
                end
                return
            end
            if wf.totemResolved or wf.shamanPending or wf.payload.lines or wf.payload.reason then return end
        end
    end
    token.finished = true
    wf.payload.reason, wf.payload.again = explicit or "avoided", true
    EmitWindfury(wf.payload)
    Decide("WFR", "typed", "avoided", 0)
    if not explicit and AloneWithoutPet() then
        local wait = { at = win.extraAt, payload = wf.payload, solo = true }
        state.wfAwait = wait
        ns.After(K.AVOID_TO + .05 - (ns.Now() - win.extraAt), function()
            if state.wfAwait == wait then state.wfAwait = nil end
        end)
    end
end

-- One weapon, one proc context: Forever shamans cannot dual wield.
-- 439440 signs the context; a white hit or Stormstrike supplies
-- its trigger. Wait for the whole client line window before deciding the amounts.
-- A line the weapon's or the totem's amount may be taken from, where no readable link
-- names it (shown, a wrong one now and then is better than none).
-- The player's own direct spell line after the swing: neither Stormstrike's, nor one
-- right after a cast or heal of the player's, nor one naming another spell.
local function FreeStrike(entry, record, ids)
    local lag = entry.at - record.at
    -- A line right before a kill the game names as another unit's killed that one.
    if entry.otherKill then return false end
    -- "hit": the line had a physical result on the target right after it, as every own spell
    -- line on Forever has. The better sign of
    -- the target's; a nonphysical result (Lightning Shield, Flametongue) leaves it out.
    local kind = entry.kind == "free" or (entry.kind == "hit" and entry.physical == true)
    return not entry.used and kind and (entry.spell == nil or (ids and ids[entry.spell]))
        and entry.after ~= "cast" and entry.after ~= "heal" and entry.after ~= "storm"
        and (entry.event == "SPELL_DAMAGE" or SpellMiss(entry.event)) and lag >= 0
        and (lag <= K.WEAPON_TAIL + .000001 or (SpellMiss(entry.event) and lag <= K.WEAPON_MISS_TAIL))
end

-- Up to most lines for a proc, those with a physical result on the target first, in log order.
local function PickStrikes(batch, record, most, ids)
    local picked = {}
    for pass = 1, 2 do
        for _, entry in ipairs(batch.lines) do
            if #picked < most and not entry.picking and FreeStrike(entry, record, ids)
                and (pass == 2 or entry.kind == "hit") then
                entry.picking, picked[#picked+1] = true, entry
            end
        end
    end
    for _, entry in ipairs(picked) do entry.picking = nil end
    table.sort(picked, function(a, b) return a.index < b.index end)
    return picked
end

-- Windfury Totem at a shaman's swing: Forever writes its extra attack as a spell line of
-- its own ("Windfury Totem hit", no white extra swing; a shaman's test). The
-- first such line the weapon left over is the totem's. With both procs at one swing the
-- lines may come in any order; one of them can then stand on the other's card.
local function ShamanTotem(batch)
    if batch.totemDone then return end
    batch.totemDone = true
    local record = batch.record
    local twf = record.totemWf or (record.root and record.root.totemWf)
    if not (twf and twf.payload and twf.payload.confirmed and batch.typed and ns.wfLinesOn) then return end
    local payload = twf.payload
    if payload.lines then return end
    local entry = not batch.totemMiss and PickStrikes(batch, record, 1, K.TOTEM_CD)[1]
    local miss = batch.totemMiss or (entry and SpellMiss(entry.event))
    if miss then
        twf.totemResolved = true
        payload.reason, payload.again, payload.away = miss, true, batch.away or payload.away
        if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, twf.at, entry and entry.at or record.at, twf.cdAt) end
        EmitWindfury(payload)
        Decide("WFL", "totem-spell", "shown", 0)
    elseif entry then
        ShamanTotemAmount(record.at, twf, entry.spell and "totem" or "free", entry.text, batch.logProof,
            "totem-spell", entry.killed == true or nil, batch.away, entry.at)
    elseif record.targetDead then
        twf.totemResolved = true
        payload.reason, payload.again, payload.away = "died", true, batch.away or payload.away
        EmitWindfury(payload)
        Decide("WFL", "totem-spell", "died", 0)
    end
    if entry then entry.used = true end
end

local WeaponFinishCore, WeaponStrikes, WeaponPayload
local function WeaponFinish(batch, early)
    WeaponFinishCore(batch, early)
    -- Once the weapon's decision is final (the batch is let go), the totem takes what is left.
    if not early and batch.final and batch.owner == state then ShamanTotem(batch) end
end
WeaponFinishCore = function(batch, early)
    if batch.owner ~= state or batch.target ~= state.target or state.weaponBatch ~= batch
        or (not early and ns.Now() < batch.due) or not ns.wfLinesOn then return end
    if batch.logProof and not ns.LogProofValid(batch.logProof) then return end
    local record = batch.record
    -- Stormstrike cast in the swing's frame with no line after it: its hit came before the cast,
    -- the last line of that frame (with a result on the target first) is taken for it.
    if not early and batch.stormPending and batch.stormAt and not batch.stormClaimed then
        batch.stormClaimed = true
        local claimed = false
        for pass = 1, 2 do
            for i = #batch.lines, 1, -1 do
                local e = batch.lines[i]
                if not claimed and e.at == batch.stormAt and (e.kind == "hit" or (pass == 2 and e.kind == "free")) then
                    e.kind, claimed = "storm", true
                end
            end
        end
    end
    local wf = record.wf
    if not wf then
        if not early then state.weaponBatch, batch.final = nil, true end
        return
    end
    local list = WeaponStrikes(batch, record)
    if not early then
        if #list == 0 and not batch.extended and not record.targetDead then
            CheckHold(wf.payload, "no strike line")
            batch.extended, batch.due = true, record.at + K.WEAPON_MISS_TAIL + .01
            ns.After(batch.due - ns.Now(), function() WeaponFinish(batch) end)
            return
        end
        state.weaponBatch, batch.final = nil, true
        for _, entry in ipairs(list) do entry.used = true end
    end
    if #list == 0 or #list > K.STRIKES_MAX or wf.payload.lines or #wf.payload.hits > 0 then
        CheckHold(wf.payload, #list == 0 and "no strike line" or "ambiguous")
        if not early and #list == 0 and record.targetDead then
            wf.payload.reason, wf.payload.again = "died", true
            EmitWindfury(wf.payload)
        end
        return
    end
    local shown = WeaponPayload(wf.payload, list, batch, early)
    if shown > 0 then Decide("WFL", "weapon", "shown", shown) end
end

-- Public shaman trace #48: both weapon candidates share a frame, their
-- UNIT_COMBAT may arrive much later. A separately confirmed Totem hit can
-- have its own immediate physical result. Do not rank it above that pair.
local function SeparateWeaponPair(batch, record)
    local totem = record.totemWf
    if not totem or not totem.payload or not totem.payload.confirmed or batch.totemMiss or not record.procAt
        or record.procAt == totem.at then return end
    local pair, other = {}, nil
    for _, entry in ipairs(batch.lines) do
        if FreeStrike(entry, record, K.TOTEM_CD) then
            if entry.event ~= "SPELL_DAMAGE" then return end
            if entry.at == record.procAt and not entry.spell then
                pair[#pair + 1] = entry
            elseif entry.at == totem.at and not other then
                other = entry
            else
                return
            end
        end
    end
    if other and #pair == K.STRIKES_MAX then return pair end
end

-- The weapon's strike lines in a batch: those that name 439440, otherwise the free ones.
WeaponStrikes = function(batch, record)
    local list = {}
    -- A proc proves neither of two same-colored direct spells. Keep only an
    -- explicit, unprotected spell/destination identity supplied by Events.
    -- 439440 is the server damage spell for every supported main-hand rank;
    -- 16361 is a proc/imbue name, and 439441 is not a Forever main-hand strike.
    -- No text is inspected here, and no protected amount is read or compared.
    for _, entry in ipairs(batch.lines) do
        local lag = entry.at - record.at
        if entry.spell == 439440 and (entry.event == "SPELL_DAMAGE" or SpellMiss(entry.event)) and lag >= 0 and
            (lag <= K.WEAPON_TAIL + .000001 or (SpellMiss(entry.event) and lag <= K.WEAPON_MISS_TAIL)) then
            list[#list+1] = entry
        end
    end
    -- Windfury's amounts are shown, a wrong one now and then is
    -- better than none. Forever's lines carry no readable link (recordings),
    -- so where none names 439440, take the player's own direct spell lines after the
    -- proc's swing: neither Stormstrike's, nor one right after a cast or heal of the
    -- player's, nor one naming another spell. A shaman's test showed the
    -- weapon's two strikes as such lines right after the swing's. Lightning Shield or
    -- Windfury Totem in the same moment can still be taken for them.
    if #list == 0 and batch.typed then
        -- A spell of the player's cast shortly before the swing (Lightning Bolt) may land among
        -- the strikes: cap unverified "free" lines to 1, but keep up to 2 verified physical hits.
        local cast = state.flightCastAt
        local flight = cast and record.at - cast > .0005 and record.at - cast <= K.FLIGHT_MAX
        if flight then
            local all = PickStrikes(batch, record, K.STRIKES_MAX)
            local phys = {}
            for _, entry in ipairs(all) do
                if entry.kind == "hit" and entry.physical == true then phys[#phys + 1] = entry end
            end
            if #phys >= 1 then list = phys
            elseif all[1] then list = { all[1] } end
        else
            list = SeparateWeaponPair(batch, record) or PickStrikes(batch, record, K.STRIKES_MAX)
        end
    end
    return list
end

-- A proc's payload from its strike lines: their amounts, or why there is none (a miss). early: a
-- miss line before the batch is due, which may tell the reason only. How many amounts it took.
WeaponPayload = function(payload, list, batch, early)
    local lines, reason, killed = {}, nil, false
    for _, entry in ipairs(list) do
        local miss = SpellMiss(entry.event)
        if miss then reason = reason or miss
        else lines[#lines+1], killed = entry.text, killed or entry.killed == true end
    end
    if early and #lines > 0 then return 0 end
    if #lines == 0 then
        if reason and payload.reason ~= reason then
            payload.reason, payload.again = reason, true
            EmitWindfury(payload)
        end
        return 0
    end
    -- UNIT_COMBAT may arrive at +143 ms and continue after this deadline.
    -- Neither a partial report count nor solo status can veto an identified
    -- pair (or authorize an unidentified one).
    payload.lines, payload.named, payload.again, payload.reason = lines, true, true, nil
    payload.killed = killed or nil
    payload.away = batch.away or payload.away
    payload.count = #lines > 1 and #lines or nil
    EmitWindfury(payload)
    return #lines
end

-- A Windfury killing blow (a shaman's report: no card when a weapon or totem strike
-- killed). In the kill frame the strike lines and the kill come first, then the target change, then
-- the proc's callback. WinTarget let the weapon's batch go with no proc on it and the record was
-- cleared with the target: the callback finds none (BindWeapon). The batch is kept for that frame
-- (state.lostWeapon), and the proc is confirmed on its record as BindWeapon would have, with its
-- interval to the last proc (ConfirmWeapon), and shown at the swing's plate with its lines.
LostBatch = function(now)
    local lost = state.lostWeapon
    if not (lost and lost.owner == state and now >= lost.at and now - lost.at <= K.BURST_GAP) then return nil end
    local batch = lost.batch
    if not (batch.killAt and now >= batch.killAt and now - batch.killAt <= K.BURST_GAP)
        or not (ns.wfLinesOn and batch.typed) then return nil end
    if batch.logProof and not ns.LogProofValid(batch.logProof) then return nil end
    return lost, batch
end
function D.LostWeaponProc(now, candidate)
    local lost, batch = LostBatch(now)
    if not lost or lost.weaponDone then return false end
    local record = batch.record
    if record.wf or now - record.at < 0 or now - record.at > K.PROC_LAG then return false end
    lost.weaponDone = true
    record.weaponCandidate = candidate
    state.wfAnchor = { anchor = record.anchor or {} }
    local confirmed = ConfirmWeapon(now, record, candidate, candidate.edge, true)
    state.wfAnchor = nil
    if not confirmed or not record.wf then
        RecNote(now, "=weapon-lost:no")
        return false
    end
    local payload = record.wf.payload
    payload.away = true
    local list = WeaponStrikes(batch, record)
    for _, entry in ipairs(list) do entry.used = true end
    if #list == 0 or #list > K.STRIKES_MAX or payload.lines then
        CheckHold(payload, #list == 0 and "no strike line" or "ambiguous")
        if #list == 0 then
            payload.reason, payload.again = "died", true
            EmitWindfury(payload)
        end
        RecNote(now, "=weapon-lost:" .. (#list == 0 and "died" or "hold"))
        return true
    end
    local shown = WeaponPayload(payload, list, batch)
    RecNote(now, "=weapon-lost:shown/" .. shown)
    if shown > 0 then Decide("WFL", "weapon-lost", "shown", shown) end
    return true
end
-- The totem's proc in the same frame (OnWindfuryCooldown): it takes a line the weapon left over, as
-- ShamanTotem does once a batch is let go.
function D.LostTotemProc(now, payload)
    local lost, batch = LostBatch(now)
    if not lost or lost.totemDone or payload.lines then return end
    lost.totemDone = true
    local entry = not batch.totemMiss and PickStrikes(batch, batch.record, 1, K.TOTEM_CD)[1]
    local miss = batch.totemMiss or (entry and SpellMiss(entry.event))
    if not (miss or entry) then return end
    if entry then entry.used = true end
    if miss then
        payload.reason, payload.again = miss, true
    else
        payload.lines, payload.again, payload.reason, payload.count = { entry.text }, true, nil, nil
        payload.killed = entry.killed == true or nil
    end
    payload.away = true
    if state.wf and state.wf.payload == payload then state.wf.totemResolved = true end
    if ns.OnWindfurySpellResolved then pcall(ns.OnWindfurySpellResolved, now, entry and entry.at or nil) end
    EmitWindfury(payload)
    RecNote(now, "=totem-lost:shown/" .. (miss and 0 or 1))
    Decide("WFL", "totem-lost", "shown", miss and 0 or 1)
end

function WeaponSwing(now, isMain, extra, storm)
    if not (ns.wfAmounts and ns.wfLinesOn) then return end
    local batch = state.weaponBatch
    if not isMain then
        -- No second weapon exists on Forever. Unexpected off-hand events may not
        -- create a proc context or contribute a white amount to the spell lines.
        if batch then batch.prev, batch.last = "offhand", nil; batch.over = true end
        return
    end
    -- Public issue #48 L809-900: a white swing and Stormstrike can share a
    -- frame. Retain an already signed record when Stormstrike follows it; the
    -- same hypothetical cooldown may precede either trigger in that frame.
    local shared = storm and batch and batch.target == state.target and batch.record.at == now
    local keepWf = storm and not shared and batch and batch.owner == state and batch.target == state.target
        and now <= batch.due and now - batch.at <= 0.06
        and batch.record and batch.record.wf and #WeaponStrikes(batch, batch.record) == 0
    local record = storm and ((shared or keepWf) and batch.record or { at = now, target = state.target }) or state.hands[0]
    if not keepWf and (not record or record.at ~= now) then return end
    if shared and not record.storm and record.wf and check.active and check.lastProc == now then
        check.white, check.storm = check.white - 1, check.storm + 1
    end
    if storm and not keepWf then record.storm = true end
    -- Stormstrike's cast after lines of its own frame: if no line follows the cast, one before
    -- it was Stormstrike's (StormClaim, when the strikes are taken).
    if shared or keepWf then batch.stormAt = now end
    if storm and not shared and not keepWf and batch and batch.owner == state and batch.target == state.target and now <= batch.due then
        -- Stormstrike soon after a proc's swing: that swing's lines are all in; decide them now.
        batch.due = now
        WeaponFinish(batch)
        batch = state.weaponBatch
    end
    if not keepWf and (not batch or batch.target ~= state.target or now > batch.due or (storm and not shared)) then
        batch = { owner = state, target = state.target, at = now, record = record,
            lines = {}, heals = {}, due = now + K.WEAPON_TAIL + .01, typed = ns.lineTyped,
            solo = AloneWithoutPet(), logProof = ns.CaptureLogProof and ns.CaptureLogProof() }
        state.weaponBatch = batch
        ns.After(batch.due - ns.Now(), function() WeaponFinish(batch) end)
    end
    batch.prev, batch.prevAt, batch.swing, batch.last = storm and "storm" or (extra and "extra" or "swing"), now, record, nil
    batch.cdVeto = nil
    batch.healPending = nil
    batch.typedSwing, batch.typedSwingAt, batch.typedSwingKind = record, now, batch.prev
    if storm then batch.stormPending = true end
end

local function WeaponStep(now)
    local batch = state.weaponBatch
    if not batch or batch.target ~= state.target or now > batch.due then return nil end
    if batch.prevAt ~= now then batch.prev, batch.healPending = nil, nil end
    if batch.last and batch.last.at ~= now then batch.last = nil end
    if batch.cdVeto and batch.cdVeto.at ~= now then batch.cdVeto = nil end
    return batch
end

local function WeaponLine(now, text, kind, event, identifiedKill, spellID)
    local batch = WeaponStep(now)
    if not batch or batch.closed then return end
    local previous = batch.last or (identifiedKill and batch.killCandidate)
    batch.last, batch.cdVeto = nil, nil
    batch.killCandidate = nil
    if kind == "kill" then
        batch.killAt = now
        batch.unmatchedKill = not identifiedKill
        -- A colored kill has no readable destination. Keep collecting the
        -- entire batch; only a matched normal death event may mark its line.
        if identifiedKill and previous and previous.at == now then previous.killed = true end
        if not identifiedKill and previous and previous.at == now then
            batch.killCandidate, previous.killLine = previous, true
        end
        if not batch.typed then batch.over = true end
    end
    if kind == "own" then
        if #batch.lines >= K.WIN_LINES then batch.over = true; return end
        local k, swing = batch.prev or "free", batch.swing
        if batch.typed then
            if event == "SWING_DAMAGE" then
                k = "white"
                if batch.typedSwing and batch.typedSwingAt == now then
                    k, swing = batch.typedSwingKind, batch.typedSwing
                    batch.typedSwing = nil
                end
            elseif event == "SPELL_DAMAGE" or SpellMiss(event) then
                k = "free"
                if now - batch.record.at > K.WEAPON_TAIL and event == "SPELL_DAMAGE" then batch.record.blocked = true end
                if batch.stormPending and (batch.stormAt or batch.record.at) == now then
                    k, swing, batch.stormPending = "storm", batch.record, nil
                end
            else
                k = "ignored"
            end
        end
        local entry = { at = now, text = text, kind = k, event = event, spell = spellID, index = #batch.lines + 1, swing = swing,
            after = batch.prevAt == now and batch.prev or nil }
        batch.lines[#batch.lines + 1], batch.last = entry, entry
        if spellID == 439440 then
            batch.identified = true
            -- Events supplied readable original spell/source/destination
            -- identity. This may corroborate a still-pending first callback,
            -- not create a proc from an untyped line or a generic API poll.
            local record = batch.record
            if event == "SPELL_DAMAGE" and now-record.at >= 0 and now-record.at <= K.PROC_LAG then
                record.weaponIdentified = true
                if record.weaponCandidate then BindWeapon(now, record.weaponCandidate) end
            end
        end
        if batch.typed and SpellMiss(event) then ns.After(K.FRAME_LATER, function() WeaponFinish(batch, true) end) end
        if entry.kind == "swing" or entry.kind == "storm" then swing.line = entry end
        if entry.kind == "heal" and batch.healPending then batch.healPending.after = entry end
    end
    batch.prev, batch.healPending = nil, nil
end

local function WeaponHit(now, action, school)
    local batch = WeaponStep(now)
    if not batch then return end
    batch.killCandidate = nil
    if batch.typed and action == "WOUND" and type(school) == "number" then
        if school % 2 == 1 then
            batch.physical = (batch.physical or 0) + 1
        else
            batch.nonphysical = batch.nonphysical or {}
            batch.nonphysical[#batch.nonphysical+1] = now
        end
    end
    -- A weapon cooldown can be delivered between a spell line and its
    -- result. Keep that line only as an exclusion witness across the callback;
    -- this never supplies a target amount or turns the hit into a proc.
    local last = batch.last or batch.cdVeto
    if action == "WOUND" and last then
        -- A known nonphysical spell result can exclude its own spell line (Flametongue).
        -- A physical result in this frame is NOT a weapon strike: it can be an ally's.
        if batch.typed and last.kind == "storm" and (batch.stormAt or batch.record.at) == now
            and type(school) == "number" and school % 2 == 1 then
            last.kind = "trigger"
        elseif not batch.typed or last.event == "SPELL_DAMAGE" then
            last.kind = "hit"
            last.physical = type(school) == "number" and school % 2 == 1
            if batch.typed and (type(school) ~= "number" or school % 2 == 1) then batch.over = true end
        end
    end
    batch.last, batch.prev, batch.healPending, batch.cdVeto = nil, nil, nil, nil
end

local function WeaponHeal(now)
    local batch = WeaponStep(now)
    if not batch then return end
    batch.cdVeto = nil
    if batch.typed then batch.last = nil; return end
    -- A heal's own line follows its event. Keep the preceding candidate tentative until
    -- that following line is confirmed; never pay for one heal with two damage lines.
    batch.healPending = nil
    if batch.last and (batch.last.kind == "free" or batch.last.kind == "extra") then
        local hold = { before = batch.last, kind = batch.last.kind }
        batch.heals[#batch.heals + 1], batch.healPending = hold, hold
        batch.last.kind = "heal"
    end
    batch.last, batch.prev, batch.prevAt = nil, "heal", now
end

local function WeaponCast(now, proc, attackKind, nonPhys)
    if attackKind == "stormstrike" and ns.lineTyped then
        WeaponSwing(now, true, false, true)
        WeaponWait(now)
        -- The totem's event came first in this frame: the Stormstrike is its root.
        if state.cdWait == now and ShamanStormTotem(now) then state.cdWait = nil end
        return
    end
    if not proc and nonPhys then return end
    if not proc then state.lastWeaponCast = now end
    local batch = WeaponStep(now)
    if not batch then return end
    if not proc and now - batch.record.at >= 0 then batch.record.blocked = true end
    batch.last, batch.prev, batch.prevAt, batch.cdVeto = nil, not proc and "cast" or nil, now, nil
    batch.healPending = nil
end

local function WindowEnd(token)
    if token.owner ~= state or not ns.wfLinesOn then return end
    if token.finished then return end
    if token.logProof and not ns.LogProofValid(token.logProof) then return end
    -- A confirmed kill belongs to its old window even when a new target already opened one.
    if token.death then
        if not ns.wfAmounts and Totem.HasActiveWaiter(token.target)
            and HasSpellCandidate(token.target, token.at, WindowTail()) then
            return
        end
        local payload = token.death.payload
        if not payload.lines and not payload.reason and not token.death.totemResolved then
            payload.reason, payload.again, payload.away = "died", true, true
            EmitWindfury(payload)
        end
        return
    end
    if win.token ~= token then return end
    local at = token.at
    -- When the extra swing already brought its own white SWING_DAMAGE (same frame or split into
    -- the very next frame <= 60 ms, e.g. Hand of Justice overlapping a Forever Windfury Totem spell
    -- hit), allow an unambiguous verified free physical SPELL_DAMAGE to claim Windfury instead of
    -- falling through to the white extra swing. Without an extra SWING_DAMAGE (possible next-swing
    -- Heroic Strike/Cleave replacement), stay namedOnly.
    local extraOwn = token.extraAnnounced == true and win.extras == 1
        and (win.extraLine ~= nil or win.extraWhiteSeen == true)
    local namedOnly = (win.extras ~= 0 and not (win.extras == 1 and (win.extraLine ~= nil or win.extraWhiteSeen)))
        or win.overflow == true
    if win.typed and win.wfConfirmed and not ns.wfAmounts and token.wf and token.wf.at >= at - K.SAME_FRAME then
        if Totem.Resolve(at, token.wf, token.target, token.logProof, WindowTail(),
            token.away, namedOnly, false, extraOwn) then
            token.finished = true
            return
        end
    end
    -- Source colors cannot distinguish a missed swing followed by an own heal.
    -- Validated event colors can: exactly one main-hand extra SWING_DAMAGE line,
    -- no off-hand ambiguity, and a Totem proc on the root swing. Echo batching,
    -- unrelated spells and heals do not erase that positive identification.
    if win.typed and win.wfConfirmed and not token.totemMiss and win.extras == 1 then
        local lines, main, spells, special, killed, specialKilled = {}, false, 0, nil, false, false
        for i = 1, win.n do
            if win.event[i] == "SWING_DAMAGE" and win.kind[i] == "swing" and win.time[i] == at then main = true end
            if win.event[i] == "SWING_DAMAGE" and win.kind[i] == "extra" then
                lines[#lines + 1] = win.text[i]
                killed = killed or win.killIndex == i
            end
            if win.time[i] == win.extraAt and win.event[i] == "SPELL_DAMAGE" then
                spells = spells + 1
                if win.kind[i] == "special" then special, specialKilled = win.text[i], win.killIndex == i end
            end
        end
        if #lines == 0 and spells == 1 and special and win.specialCastAt == win.extraAt
            and win.otherCastAt ~= win.extraAt then lines[1], killed = special, specialKilled end
        local wf = token.wf
        if main and not win.typedExtraBad and #lines == 1 and wf and wf.payload.confirmed then
            local function publish()
                if token.finished or token.owner ~= state or wf.totemResolved or wf.shamanPending
                    or wf.payload.lines or wf.payload.reason
                    or (token.logProof and not ns.LogProofValid(token.logProof)) then return end
                if not ns.wfAmounts and Totem.Resolve(at, wf, token.target, token.logProof, WindowTail(), token.away, namedOnly, false, extraOwn) then
                    token.finished = true
                    return
                end
                if ns.wfAmounts and wf.family == "totem" and token.extraAnnounced then
                    -- On Forever, a shaman's Windfury Totem produces a spell line (ShamanTotem),
                    -- never a SPELL_EXTRA_ATTACKS white swing: do not borrow an announced white
                    -- extra swing (e.g. HoJ) when the Totem missed or had no spell hit.
                    token.finished = true
                    return
                end
                if not ns.wfAmounts then
                    local deferTo = Totem.DeferredUntil(wf)
                    if wf.totemResolved then token.finished = true; return end
                    if deferTo then
                        ns.After(math.max(0.001, deferTo - ns.Now() + 0.001), publish)
                        return
                    end
                    if TrailingSpellConflict(token.target, at, win.extraAt, wf, WindowTail(), token.extraAnnounced) then
                        CheckHold(wf.payload, "ambiguous")
                        token.finished = true
                        return
                    end
                    if not ns.spellMissLines and wf.target == token.target and ns.Now() < at + K.HIT_LAG_SURE then
                        wf.inferredWhite = true
                        Totem.Resolve(at, wf, token.target, token.logProof, WindowTail(), token.away, namedOnly, false, extraOwn)
                    end
                end
                wf.payload.lines, wf.payload.again, wf.payload.count = lines, true, nil
                wf.payload._checkWhy = nil
                wf.payload.killed = killed or nil
                wf.payload.away = token.away or wf.payload.away
                token.finished = true
                EmitWindfury(wf.payload)
                Decide("WFL", "SX+typed", "shown", 1)
            end
            -- Hold inferred white extra lines for non-shaman Windfury Totem until HIT_LAG_SURE
            -- when spell miss lines are enabled, the callback trailed the extra swing, or a free
            -- physical spell line is already present in the window, so a Totem spell result wins
            -- cleanly before any white amount shows. For a shaman's Totem proc, wait past
            -- WeaponFinish (WEAPON_TAIL + 0.02) so ShamanTotem claims any free spell line first.
            local waitUntil = 0
            local cdAt = wf.cdAt or wf.at
            if not ns.wfAmounts then
                if ns.spellMissLines or (not token.away and cdAt and win.extraAt and cdAt > win.extraAt)
                    or (not namedOnly and HasSpellCandidate(token.target, at, WindowTail())) then
                    waitUntil = at + K.HIT_LAG_SURE
                end
            elseif wf.family == "totem" then
                waitUntil = at + K.WEAPON_TAIL + 0.02
            end
            if ns.Now() >= waitUntil then publish()
            elseif not token.whitePending then
                token.whitePending = true
                if not ns.wfAmounts then
                    Totem.Resolve(at, wf, token.target, token.logProof, WindowTail(), token.away, namedOnly, false, extraOwn)
                end
                ns.After(math.max(0, waitUntil - ns.Now()), publish)
            end
            return
        end
    end
    -- The public reasons: a paladin's with the totem's event, a shaman's with Windfury Weapon's (WindowReason).
    -- Every class's: the totem's event at the swing confirms the proc for anyone in
    -- the group (everyone gets Windfury's numbers).
    local reason = WindowReason(at)
    if reason then
        local wf = token.wf or state.wf
        -- The target changed since the swing: no result of the old one will come, and a message
        -- would stand at the new one. "died" goes to the place without a nameplate instead.
        local moved = token.target ~= state.target
        if moved and reason == "nohit" then
            Decide("WFR", reason, "lost", 0)
        elseif not (wf and wf.at >= at - K.SAME_FRAME and not wf.payload.lines and not wf.totemResolved) then
            Decide("WFR", reason, "none", 0)
        elseif reason == "nohit" then
            TypedMiss(token)
        elseif reason == "died" and not ns.wfAmounts and Totem.HasActiveWaiter(token.target)
            and (HasSpellCandidate(token.target, at, WindowTail())
                or (not token.away and ns.Now() < at + WindowTail())) then
            Decide("WFR", reason, "defer", 0)
        else
            wf.payload.reason, wf.payload.again = reason, true
            if moved or token.away then wf.payload.away = true end
            EmitWindfury(wf.payload)
            Decide("WFR", reason, "shown", 0)
        end
        return
    end
    if token.wf and not token.wf.totemResolved and not token.wf.payload.lines and not token.wf.payload.reason
        and not (not ns.wfAmounts and Totem.HasActiveWaiter(token.target)) then
        CheckHold(token.wf.payload, token.away and "target lost" or "no safe line")
    end
end

-- No living enemy targeted at the swing (from pack to pack: the last one died and the target went
-- with it). The game then makes the struck enemy the target a few ms after the swing, before
-- Windfury's lines come (a /hc check: callback +19 ms, lines +31 ms, the
-- card withheld as "target changed"). A dead target counts only where no seal remembers it.
local function NoTargetAtSwing()
    if type(_G.UnitExists) ~= "function" then return false end
    local ok, exists = pcall(_G.UnitExists, "target")
    if not (ok and Plain(exists)) then return false end
    if not exists then return true end
    if ns.sealClass or type(_G.UnitIsDead) ~= "function" then return false end
    local okD, dead = pcall(_G.UnitIsDead, "target")
    return okD and Plain(dead) and dead == true or false
end

-- A swing of either hand. One of the main hand opens a window, unless it comes so soon after the
-- last that it is an extra attack's own swing event (where the client sends one): the line right
-- after it is then the extra attack's. In the very frame of the last too, as D.OnSwing takes it
-- (the server sends the extra swing 12 ms after the swing, forever-bugs #455): opened anew there,
-- the window lost the swing's own line and made the extra attack's the swing's.
function D.WinSwing(now, isMain, duration)
    D.DropTotemLine(now)
    Step(now)
    if win.after == "next" then win.after = true end
    win.last = nil
    local extra = isMain and not win.after and win.at ~= nil and now - win.at <= K.EXTRA_GAP
        and type(duration) == "number" and duration >= K.EXTRA_MIN
    WeaponSwing(now, isMain, extra)
    if isMain and not extra then wfRec.Swing(now); RecNote(now, "SW")
    elseif isMain then RecNote(now, "XS"); D.RecMark(now)
    else RecNote(now, "OH") end
    if isMain and not extra then
        win.overflow = false
        win.at, win.n, win.seqN, win.after, win.died, win.extras = now, 0, 0, false, false, 0
        win.echoFirst, win.echoSecond, win.echoBad, win.extraAt, win.extraLine, win.wfConfirmed = nil, nil, nil, nil, nil, nil
        -- Totem events can precede the swing in the same frame, just like the weapon's.
        -- Exact frame equality prevents reusing an older proc at the next swing.
        win.wfConfirmed = state.totemCdAt == now or nil
        -- Windfury Weapon's event may come in the swing's frame before the swing event.
        win.extraHeard, win.killed, win.weaponCd, win.offhand = nil, nil, (state.weaponCdAt == now) or nil, nil
        win.killIndex, win.targetDead = nil, nil
        local token = { at = now, owner = state, target = state.target, logProof = ns.CaptureLogProof and ns.CaptureLogProof(),
            noTarget = NoTargetAtSwing(), totemMiss = state.totemMissAt == now or nil }
        win.typed = ns.lineTyped
        win.typedExtraBad, win.offhandAt, win.extraOffhand, win.extraWhiteSeen = nil, nil, nil, nil
        win.specialCastAt, win.otherCastAt = nil, nil
        local record = state.hands[0]
        token.wf = record and record.totemWf
        win.token = token
        ns.After(WindowTail() + 0.01, function() WindowEnd(token) end)
    elseif extra and now - win.at <= WindowTail() then
        win.extras = win.extras + 1
        win.extraAt = now
        win.extraHeard = false   -- until an own line of its frame comes behind it (WindowReason)
        if win.typed then
            local token = win.token
            ns.After(K.FRAME_LATER, function() TypedMiss(token) end)
        end
    end
    -- The off hand's swing in the main hand's window: its own line may stand among the free ones
    -- (WeaponLines; two weapons in one frame).
    if not isMain and win.at and now - win.at <= WindowTail() then
        win.offhand, win.offhandAt = true, now
        if win.extraAt == now then win.extraOffhand = true end
    end
    if extra and win.offhandAt == now then win.extraOffhand = true end
    win.prev, win.prevAt = extra and "extra" or "swing", now
    -- An off-hand line is positively identified by its own event. It cannot take
    -- the main-hand extra's slot; two unpaired swings in one frame stay ambiguous.
    if win.typedSwing and win.typedSwingAt == now and win.extraAt == now then win.typedExtraBad = true end
    win.typedSwing, win.typedSwingAt = isMain and win.prev or "offhand", now
    Note(now, extra and "SX" or (isMain and "SW" or "OH"))
end

-- Before the 11 November hotfix extra swings also generated Echoes. Keep that positive
-- legacy proof for source-colored captures; never require it for typed amounts,
-- or interpret its absence as a miss. Extras store copies only on an actual Echo.
local function EchoSeal(record, id)
    if record.recast and record.recast.echo == id then return record.recast end
    if record.hitContext then
        local seal = record.activeSeal or record.seal
        if seal and seal.echo == id then return seal end
        return
    end
    local seal = record.activeSeal or record.seal
    if seal and seal.echo == id then return seal end
    if record.seal and record.seal.echo == id then return record.seal end
end

function D.WinEcho(now, id)
    if not K.ECHO_IDS[id] then return end
    -- An observed Echo is positive evidence even if talent data were unavailable at login.
    ns.unsealedWrath = true
    state.echoWrath = true
    local record = state.swingRecord
    local release = state.release
    -- As with the confirmed white-kill Echo below, a target disappearing in
    -- this very frame does not invalidate its last swing's matching Echo.
    -- A later frame or a new swing can never certify that old stored copy.
    if record and (record.target == state.target or record.lostAt == now)
        and now - record.at >= 0 and now - record.at <= K.WF_TAIL then
        local observed = EchoSeal(record, id)
        if observed and observed.echo == id then
            -- Retain the positive copy evidence even when the target vanished
            -- earlier in this frame. It is the same permitted matching window
            -- as release.echo below; later frames and new swings stay excluded.
            if not record.echo then record.echo = id end
            ConfirmCopy(record.at)
        end
    end
    if release and release.record == record and release.killingSwing and now - release.at >= 0
        and now - release.at <= K.WF_TAIL and release.by.echo == id
        and (record.target == state.target or record.lostAt == now) then
        release.echo = true
        if release.landed then Settle(release) end
    end
    if record and record.target == state.target and now - record.at >= 0 and now - record.at <= K.WF_TAIL then
        local observed = EchoSeal(record, id)
        if observed and not record.echo then record.echo = id end
        if not observed then
            record.echoCandidates = record.echoCandidates or {}
            record.echoCandidates[id] = true
        end
        -- The first Echo can arrive after an unknown-capability swing was skipped. Recover
        -- only this swing and only under its own seal; no speculative earlier stacks.
        if observed and observed.echo == id and not record.proven and not record.extra then
            record.proven = true
            if state.provenSeal ~= observed or not state.provenAt or record.at-state.provenAt > K.STACK_TIME then
                state.provenSeal, state.provenCopies = observed, 0
            end
            state.provenAt = record.at
            state.provenCopies = math.min(K.STACK_MAX, (state.provenCopies or 0) + 1)
            if state.copyUnknown and state.provenCopies == K.STACK_MAX then
                state.copyUnknown, state.copyUnknownSeal = nil, nil
                NotifyCopies()
            end
        end
        if observed and record.echo == id and not record.counted then
            -- A missing line may have provisionally rolled this swing back.
            -- Its own Echo restores the historical action, not the new seal
            -- that may have been cast while the answer was on its way.
            Attack(record.at, observed)
            record.recounted = record.recast ~= nil
            if record.recastLate and record.recast == observed then record.lateRecast = true end
        elseif observed and record.echo == id and record.activeSeal ~= observed then
            AttackAgain(record.at, observed)
            record.recounted = true
            if record.recastLate then record.lateRecast = true end
        end
        EchoRecount(record)
        local consumed = state.release
        if consumed and consumed.record == record and record.echo == consumed.by.echo then
            if not state.claimedCopies[consumed.seal] then state.claimedCopies[consumed.seal] = true; state.claimedSnap = nil end
            local stack = state.stack
            -- This Echo proves consumption of the uncertain old inventory
            -- and the first copy in a new one. Do not carry old uncertainty
            -- across that boundary; the old release retains its own flag.
            if state.copyUnknown and state.copyUnknownSeal == consumed.seal and stack.seal == consumed.by
                and stack.times.soundProof and stack.times.soundProof[1] == record then
                state.copyUnknown, state.copyUnknownSeal = nil, nil
                NotifyCopies()
            end
        end
        if state.recast and state.seal and state.seal.echo == id and state.sealCastAt
            and record.at >= state.sealCastAt then state.recastSwing = state.recastSwing or record.at end
    end
    if not (win.at and now >= win.at and now - win.at <= K.WF_TAIL) then return end
    if win.extras == 0 then
        if win.echoFirst then win.echoBad = true else win.echoFirst = id end
    elseif win.extras == 1 then
        -- The first Echo, the extra swing, its line, and this Echo are ordered events.
        -- Two of them can share a client frame; that alone does not make them duplicates.
        if win.echoFirst ~= id or not win.extraAt or now < win.extraAt or not win.extraLine or win.echoSecond then
            win.echoBad = true
        else
            win.echoSecond = true
        end
    end
end

-- Own kill colors have no readable target identity. They veto an exact seal
-- split in the current attack context, never prove which seal hit or died.
function D.OnOwnKill(now)
    state.ownKillLineAt = now
    if state.target then state.target.ownKillLineAt = now end
    for _, cast in ipairs(state.pendingHolyCasts) do
        if cast.projectile and not cast.area and cast.lineAt == now and cast.target == state.target then
            ResolveHoly(cast, cast.target)
        end
    end
    local frame = state.nameFrame
    if frame and frame.at == now then
        frame.sealsBeforeKill = frame.has.C and frame.has.R and SealOnlyFrame(frame)
    end
    local record = state.swingRecord
    ObserveTargetDeath(record)
    if record and record.target == state.target and now >= record.at and now-record.at <= K.HIT_LAG_SURE then
        record.ownKill, record.ownKillAt = true, now
    end
    for _, pending in ipairs(state.sealPending) do
        if pending.target == state.target and now >= pending.start then
            pending.ownKill, pending.ownKillAt = true, now
        end
    end
    local burst = state.burst
    if burst and burst.target == state.target and now >= burst.start and now-burst.start <= K.HIT_LAG_SURE then
        burst.ownKill, burst.ownKillAt = true, now
    end
end

-- A line of the combat log window. kind: "own" (the player's colour), "kill" (the player's killing
-- blow) or "other". text: the line as the game wrapped it, kept but never read.
K.REC_EVENTS = { SWING_DAMAGE = "sw", SWING_MISSED = "swm", SPELL_DAMAGE = "sp", SPELL_MISSED = "spm",
    SPELL_MISSED_DODGE = "spmd", SPELL_MISSED_PARRY = "spmp", SPELL_MISSED_MISS = "spmm",
    SPELL_MISSED_RESIST = "spmr", SPELL_MISSED_IMMUNE = "spmi", SPELL_MISSED_ABSORB = "spma",
    SPELL_MISSED_REFLECT = "spmf", SPELL_MISSED_BLOCK = "spmb", SPELL_MISSED_EVADE = "spme",
    SPELL_MISSED_DEFLECT = "spmdf",
    PARTY_KILL = "kill", SPELL_HEAL = "heal", SPELL_PERIODIC_DAMAGE = "dot", SPELL_EXTRA_ATTACKS = "xa" }
function D.WinLine(now, text, kind, event, identifiedKill, spellID, rawSpell, verifiedTarget, prevTargetMatch)
    if RecCanNote(now) then
        -- Only whether the line is protected or carries a readable link; its text is not read.
        local form = not Plain(text) and "s" or (type(text) == "string" and text:find("|K", 1, true) and "k") or ""
        local id = (Plain(spellID) and type(spellID) == "number") and ("#" .. spellID) or ""
        RecNote(now, (kind == "own" and "L" or (kind == "kill" and "K" or "o"))
            .. (Plain(event) and type(event) == "string" and (K.REC_EVENTS[event] or "?") or "") .. form .. id)
    end
    local chain = state.chainDisplay
    if chain and chain.extraAt == now and kind == "own" and event == "SWING_DAMAGE" then
        if chain.line then chain.bad = true end
        chain.line = text
    end
    local missReason = SpellMiss(event)
    local routedToPrev = false
    if not ns.wfAmounts and prevTargetMatch and state.prevTarget and rawSpell
        and (K.TOTEM_CD[rawSpell] or (ns.TotemProc and ns.TotemProc(rawSpell, now)))
        and (event == "SPELL_DAMAGE" or missReason) then
        local loose = state.pendingLoose
        local looseForPrev = loose and loose.prevBind and loose.prevBind.target == state.prevTarget
        local sameGuidToPrev = verifiedTarget and (Totem.HasActiveWaiter(state.prevTarget) or looseForPrev)
            and not Totem.HasActiveWaiter(state.target)
            and not (state.wf and state.wf.target == state.target and not state.wf.totemResolved)
        if not verifiedTarget or sameGuidToPrev then
            routedToPrev = true
            if looseForPrev then
                state.pendingLoose = nil
                loose.confirm(false)
            end
            if event == "SPELL_DAMAGE" then
                Totem.Entry(now, "totem", text, true, nil, state.prevTarget, state.prevTargetAnchor)
            else
                Totem.Entry(now, "miss", nil, true, missReason or "avoided",
                    state.prevTarget, state.prevTargetAnchor)
            end
        end
    end
    if not routedToPrev and not ns.wfAmounts and kind == "own" and event == "SWING_DAMAGE"
        and (state.mainTriggerAt == now or win.at == now
            or (win.extraAt == now and win.token and win.token.extraAnnounced)) then
        Totem.AddStamp(state.target, "whiteLandedAts", now)
    end
    if not routedToPrev and not ns.wfAmounts and kind == "own" and event == "SPELL_DAMAGE"
        and Plain(rawSpell) and rawSpell == 20424 then
        Totem.AddStamp(state.target, "holyHitAts", now)
    end
    local unknownMiss
    if not routedToPrev and not ns.wfAmounts and kind == "own" and missReason then
        if rawSpell and (K.TOTEM_CD[rawSpell] or (ns.TotemProc and ns.TotemProc(rawSpell, now))) then
            Totem.Entry(now, "miss", nil, verifiedTarget, missReason)
        elseif rawSpell == nil then
            local precise = missReason == "DODGE" or missReason == "PARRY" or missReason == "MISS"
            local entry = Totem.Entry(now, "unknown miss", nil, nil, precise and missReason or nil)
            if missReason == "RESIST" or missReason == "REFLECT" or missReason == "IMMUNE" or missReason == "ABSORB" then
                entry.nonPhysMiss = missReason
            end
            if precise or event == "SPELL_MISSED" then unknownMiss = entry end
        end
    end
    local line = SpellLine(now, kind, event, rawSpell)
    PhysLine(now, text, line, spellID ~= nil, kind == "own" and ns.sealClass == true
        and (event == "SPELL_DAMAGE" or event == "RANGE_DAMAGE" or event == "DAMAGE_SHIELD" or event == "SPELL_PERIODIC_DAMAGE"),
        routedToPrev, event)
    if unknownMiss then
        local cur = state.physPending
        -- A same-frame non-totem SPELL_MISSED (e.g. SoC DODGE) must not overwrite an
        -- open same-frame Windfury/free damage line waiting for its UC WOUND.
        if not (cur and cur.at == now and (cur.kind == "free" or cur.kind == "totem")) then
            state.physPending = unknownMiss
        end
    end
    Totem.Line(now, text, kind, event)
    WeaponLine(now, text, kind, event, identifiedKill, spellID)
    Step(now)
    local previous = win.last
    win.last = nil
    if event == "SPELL_EXTRA_ATTACKS" then
        -- Extra attacks also come from HoJ/Reckoning/Thrash/Sword Spec. This
        -- independent line corroborates a named Totem proc, never creates one.
        if check.active then check.extraLines = check.extraLines + 1 end
        if win.token and win.token.target == state.target and win.at and now-win.at <= WindowTail() then
            win.token.extraAnnounced = true
            ConfirmExtraLine(win.token)
        end
    end
    if win.typed and win.extraAt == now and kind == "other" then win.extraHeard = true end
    -- A landed swing's line, or its killing blow's, comes in the swing's own frame (README).
    if win.extraAt == now and (kind == "own" or kind == "kill")
        and (not win.typed or event == "SWING_DAMAGE" or event == "SPELL_DAMAGE" or event == "PARTY_KILL") then win.extraHeard = true end
    if kind == "own" then
        local k, after = "free", win.after
        if win.after == true then
            k = "after"
        elseif win.after == "next" then
            win.after = true   -- this one is the killing blow
        elseif win.prev == "swing" then
            k = "swing"
        elseif win.prev == "extra" then
            k = "extra"
        elseif win.prev == "cast" then
            k = "cast"
        elseif win.prev == "heal" then
            k = "heal"
        end
        if win.typed then
            k = "typed"
            -- PARTY_KILL can precede the killing white swing's line in this frame.
            -- The transition from "next" to true must not discard that same line.
            if (event == "SWING_DAMAGE" or event == "SWING_MISSED") and after ~= true and win.typedSwingAt == now then
                k = win.typedSwing or "typed"
                if win.extraAt == now and not win.typedSwing then win.typedExtraBad = true end
                win.typedSwing = nil
            elseif (event == "SWING_DAMAGE" or event == "SWING_MISSED") and after ~= true and win.extraAt and not win.extraWhiteSeen
                and not win.extraOffhand and now > win.extraAt and now - win.extraAt <= 0.06
                and (not win.typedSwing or win.typedSwing == "extra") then
                win.extraWhiteSeen = true
            end
        end
        local i = Enter(now, text, k, event)
        if i then
            win.last, win.lastAt = i, now
            win.ownCast[i] = line   -- what the line is (SpellLine): "totem", "other", "cast", "free"
            win.late[i] = after == true or nil
            if k == "heal" then win.healBefore[i] = win.healPending end
            if k == "extra" then win.extraLine, win.extraWhiteSeen = i, true end
        end
        Note(now, "L")
    elseif kind == "kill" then
        -- Only the adjacent own damage line, in this frame and target window.
        -- No target-health query, text inspection, or inference from a group kill.
        if previous and win.after ~= true and win.token and win.token.target == state.target
            and win.time[previous] == now then win.killIndex = previous end
        if now == win.at then win.died = true end
        if win.after ~= true then
            win.killed = true
        end
        if (win.after ~= true or not ns.sealClass) and state.target then
            state.target.killLineAt = now
            if state.target.woundAt and now >= state.target.woundAt
                and now - state.target.woundAt <= K.SAME_FRAME then
                state.target.killedAt = now
                if not ns.sealClass then state.target.ownKillLineAt = state.target.woundAt end
            end
        end
        -- Once the target changed, everything after it is no part of the swing's, the killing blow
        -- of the new target too (seen as a copy's kill after the change of target
        -- leaving the next line free, which was taken for an extra attack that never came).
        if win.after ~= true then win.after = "next" end
        win.afterAt = now
        Note(now, "LK")
    else
        if win.after == "next" then win.after = true end
        Note(now, "LO")
    end
    win.prev = nil
end

-- Called only for a readable GUID matching the tracked target. PARTY_KILL also
-- proves the attacker; UNIT_DIED never marks a damage line as the killing blow.
function D.OnTargetDeath(now, own)
    state.targetDeathAt = now
    if state.target then
        state.target.deathAt = now
        if own then state.target.ownKillLineAt = now end
    end
    local record = state.swingRecord
    if record and record.target == state.target and now >= record.at and now-record.at <= K.HIT_LAG_SURE then
        record.targetDead = true
        record.ownDeath = record.ownDeath or own == true
    end
    for _, pending in ipairs(state.sealPending) do
        local origin = pending.record
        if origin and origin.target == state.target and pending.target == state.target and now >= origin.at
            and now - pending.start <= K.HIT_LAG_SURE then
            origin.targetDead = true
            origin.ownDeath = origin.ownDeath or own == true
        end
    end
    local token, batch = win.token, state.weaponBatch
    if own and ns.winOn then D.WinLine(now, nil, "kill", "PARTY_KILL", true) end
    if token and token.owner == state and token.target == state.target and win.at
        and now >= win.at and now-win.at <= WindowTail() then win.targetDead = true end
    if batch and batch.owner == state and batch.target == state.target and now <= batch.due then
        batch.record.targetDead = true
    end
    -- The ordinary event can still explain a confirmed proc when no log lines
    -- are available. An unrelated death/unknown killer cannot create a proc.
    local wf = state.wf
    if not ns.winOn and wf and wf.target == state.target and wf.payload.confirmed
        and now >= wf.at and now-wf.at <= K.WEAPON_TAIL then
        local owner = state
        ns.After(K.FRAME_LATER, function()
            if owner ~= state or state.wf ~= wf or wf.payload.lines or (wf.swings or 0) > 0 then return end
            wf.payload.reason, wf.payload.again = "died", true
            wf.payload.away = wf.target ~= state.target or nil
            EmitWindfury(wf.payload)
        end)
    end
end

-- A landed spell result pairs only with its own preceding typed damage line.
-- Miss lines are handled separately and never supply a damage amount.
function D.WinHit(now, action, school, amount, flag)
    if not ns.wfAmounts and (action == "DODGE" or action == "PARRY" or action == "MISS") then
        Totem.AddStamp(state.target, "avoidAts", now)
    end
    if action == "WOUND" and state.target then
        state.target.woundAt = now
        if state.target.killLineAt == now then
            state.target.killedAt = now
            if not ns.sealClass then state.target.ownKillLineAt = now end
        end
    end
    if state.physPending or state.physDisplacedAt then PhysHit(now, action, school, amount, flag) end
    if state.totemTrigger then Totem.Hit(now, action, school) end
    if state.weaponBatch then WeaponHit(now, action, school) end
    if not win.at then return end
    Step(now)
    if win.after == "next" then win.after = true end
    local i = win.last
    win.last, win.prev = nil, nil
    if action ~= "WOUND" then
        Note(now, "UA")
        return
    end
    if i and win.typed and win.event[i] == "SPELL_DAMAGE" and win.time[i] == now
        and type(school) == "number" and school % 2 == 1 then win.phys[i] = true end
    if i and win.kind[i] ~= "after" and (not win.typed or win.event[i] ~= "SWING_DAMAGE") then
        win.kind[i] = win.typed and win.event[i] == "SPELL_DAMAGE" and win.extraAt == now
            and type(school) == "number" and school % 2 == 1 and "special" or "hit"
    end
    local shadow = type(school) == "number" and school % 64 >= 32
    -- Its text: whether it was the player's own, by the line right before it (internal untyped replay).
    if shadow then Enter(now, i ~= nil, "shadow") end
    Note(now, shadow and "US" or "UC")
end

-- Unknown unit aliases and protected result types cannot confirm a line
-- for the target. Invalidate only the non-shaman totem pairing.
function D.UnknownTotemSchool(now)
    local e = state.physPending
    if e and e.target == state.target and now >= e.at and now - e.at <= K.BURST_GAP
        and e.kind ~= "totem" and e.kind ~= "unknown miss" then
        Totem.Entry(e.at, "uncertain hit")
    elseif state.physDisplacedTarget == state.target and state.physDisplacedAt
        and now == state.physDisplacedAt then
        Totem.Entry(state.physDisplacedAt, "uncertain hit")
    end
    state.physDisplacedAt, state.physDisplacedTarget = nil, nil
    D.DropTotemLine(now)
end

function D.DropTotemLine(now)
    local pending = state.physPending
    if pending and pending.unpaired and pending.at == (now or ns.Now()) then
        pending.unpaired.excluded = true
    end
    state.physPending = false
end

-- A different unit's adjacent result excludes a line; it supplies no damage.
function D.WinForeign(now, action)
    if action ~= "HEAL" then D.DropTotemLine(now) end
    if action ~= "WOUND" and action ~= "HEAL" then return end
    Totem.Hit(now, action, nil, true)
    local batch = WeaponStep(now)
    if batch then
        local last = batch.last or batch.cdVeto
        if last then last.kind = "foreign" end
        batch.last, batch.cdVeto = nil, nil
    end
    Step(now)
    if win.last then win.kind[win.last] = "foreign" end
    win.last, win.prev = nil, nil
end

-- A heal's own line follows its player event in the recordings. Keep a preceding
-- candidate vetoed until that following line confirms which line was the heal.
function D.WinHeal(now)
    Totem.Break(now)
    WeaponHeal(now)
    if win.typed then win.last = nil; return end
    Step(now)
    local i = win.last
    local kind = i and win.kind[i]
    win.healPending = kind == "extra" and i or nil
    win.last, win.prev = nil, nil
    if kind == "free" or kind == "extra" then
        win.kind[i] = "heal"
    end
    if kind ~= "free" then win.prev, win.prevAt = "heal", now end
    Note(now, "UH")
end

-- Another event of the client's between a line and what follows it (Events.lua: a cooldown
-- event): a hit after it is not that line's own, which comes right after its line. Only for an
-- extra attack's line, which is the one a hit that happens to follow would take the amount from.
function D.WinBreak(now, weapon, isTotem)
    local pending = state.physPending
    local keepTotem = isTotem and pending and pending.at == now
        and (pending.kind == "free" or pending.kind == "totem")
    if not keepTotem then
        if pending and pending.kind ~= "totem" and pending.kind ~= "unknown miss" and pending.at == now then
            if pending.unpaired then pending.unpaired.excluded = true end
            pending.kind = "uncertain hit"
        else
            D.DropTotemLine(now)
        end
    end
    Totem.Break(now)
    local batch = WeaponStep(now)
    if batch then
        if weapon and batch.typed then
            local last = batch.last or batch.cdVeto
            batch.cdVeto = last and last.event == "SPELL_DAMAGE" and last or nil
        else
            batch.cdVeto = nil
        end
        batch.healPending = nil
        batch.last = nil
        if batch.prev == "heal" then batch.prev = nil end
    end
    Step(now)
    win.healPending = nil
    -- A shaman's swing keeps its own line across a cooldown event in its frame: Windfury Weapon's
    -- (439440) comes there with the strikes' lines (Forever Simple Combat Text 0.20.1, Reader.lua,
    -- seen on 1.60.1.70532), and that line tells the swing's from the strikes' (WeaponLines).
    local keep = win.prev == "swing" and not ns.sealClass
    if not ns.DEV and not keep and not win.typed then win.prev = nil end
    local i = win.last
    if win.typed or (i and win.kind[i] == "extra") then win.last = nil end
end

-- A cast of the player's. proc: one that comes of a hit (a seal's, Windfury's, Strength of Stone's):
-- a line after it is no cast's own.
function D.WinCast(now, proc, spellID, attackKind, totemAttack)
    local nonPhys = Plain(spellID) and type(spellID) == "number" and K.NON_PHYS_CASTS[spellID] == true
    if not proc and not nonPhys then D.DropTotemLine(now) end
    if not ns.wfAmounts and not proc and not nonPhys then Totem.AddStamp(state.target, "attackCastAts", now) end
    -- Another class's instant attack hits physically, and its own line follows (SpellLine). A paladin's
    -- casts are told by what they are (D.OnSpellcast).
    if not proc and not ns.sealClass and not nonPhys then state.castLineAt, state.castLineHit = now, false end
    RecNote(now, "cast", (Plain(spellID) and type(spellID) == "number") and spellID or "?")
    Totem.Cast(now, proc or nonPhys, totemAttack)
    WeaponCast(now, proc, attackKind, nonPhys)
    Step(now)
    -- Keep the extra frame's evidence until its window closes: a later cast
    -- cannot erase either the replacement or the competing-spell veto.
    if attackKind == "nextswing" then
        if not win.extraAt or win.specialCastAt ~= win.extraAt then win.specialCastAt = now end
    elseif not proc and not nonPhys then
        if not win.extraAt or win.otherCastAt ~= win.extraAt then win.otherCastAt = now end
    end
    if win.after == "next" then win.after = true end
    if not proc and not nonPhys then
        win.last = nil
        win.prev, win.prevAt = "cast", now
    end
    Note(now, (proc or nonPhys) and "SP" or "SC")
end

-- A mark for the trace only: the game's "extra attacks" text.
function D.WinNote(now, code)
    state.physPending = false
    Note(now, code)
end

-- The new target after a swing without one (NoTargetAtSwing) is the enemy that swing struck: the
-- window, its proc and its lines stay, and the card goes to the new target's plate. Once per
-- window, only within ADOPT_TAIL of the swing (the game sets the struck enemy a few ms after it;
-- a later change is the player's own), only for a living enemy, and not where the old target died
-- in the window (its card stays at its own place); any other change ends it (WinTarget).
K.ADOPT_TAIL = 0.05
function D.AdoptTarget(now)
    local token = win.token
    if not (token and token.noTarget and not token.adopted and token.owner == state
        and token.target == state.target and not win.after and win.at
        and not win.targetDead and not win.killed
        and now - win.at >= 0 and now - win.at <= math.min(K.ADOPT_TAIL, WindowTail())) then return false end
    local function Is(query, ...)
        if type(query) ~= "function" then return nil end
        local ok, value = pcall(query, ...)
        if ok and Plain(value) then return value end
    end
    if Is(_G.UnitExists, "target") ~= true or Is(_G.UnitIsDead, "target") ~= false
        or Is(_G.UnitCanAttack, "player", "target") ~= true then return false end
    token.adopted = true
    local anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()
    if anchor then
        local wf = state.wf
        if wf and wf.target == state.target and wf.at >= win.at - K.SAME_FRAME then wf.payload.anchor = anchor end
        if token.wf then token.wf.payload.anchor = anchor end
        local record = state.swingRecord
        if record and record.target == state.target and record.at >= win.at - K.SAME_FRAME then record.anchor = anchor end
        -- And the swing's own, where a proc whose callback comes after a kill is shown (D.LostWeaponProc).
        local hand = state.hands[0]
        if hand and hand.target == state.target and hand.at >= win.at - K.SAME_FRAME then hand.anchor = anchor end
    end
    RecNote(now, "TGA")
    Note(now, "TG")
    return true
end

-- The target changed: what comes after is no part of the swing's.
function D.WinTarget(now)
    D.DropTotemLine(now)
    state.physDisplacedAt, state.physDisplacedTarget = nil, nil
    -- The awaited result of a missed extra attack comes for the target only: it is lost now, and
    -- its message would stand at another enemy.
    if ns.wfAmounts and state.finishTotem then state.finishTotem(true) end
    Totem.MarkAway(state.target, now)
    if state.wfAwait then state.wfAwait.lost = true end
    if win.token and win.token.target == state.target then
        win.token.away = true
        if win.token.wf and win.token.wf.totemResolved then win.token.wf.payload.away = true end
        WindowEnd(win.token)
    end
    local batch = state.weaponBatch
    if batch and (batch.typed or batch.identified) then
        batch.away, batch.due = true, now
        WeaponFinish(batch)
        -- Let go with no proc on it: the proc's callback can still come in this frame (D.LostWeaponProc).
        if batch.final and not batch.record.wf then state.lostWeapon = { at = now, owner = state, batch = batch } end
    end
    if win.token and win.token.target == state.target then win.token.wf = win.token.wf or state.wf end
    if win.token and win.token.target == state.target and WindowReason(win.at) == "died" then
        win.token.death = win.token.wf
    end
    win.after, win.last, win.prev = true, nil, nil
    Note(now, "TG")
end
