-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 cerroverb
-- Dividing Slash for Ascendance Backport 0.2. Needs Ascendance 0.9.0 (cerroverb/Ascendance-Backport).
local CONFIG = "ascendance_dividing_slash.json"
local DAMAGE_MODES = { "Rise", "Spirit Blade III" } -- Rise's motion value for the cut, or the game's own
local RISE_DAMAGE = 1
local cfg = { enabled = true, always = false, damage = RISE_DAMAGE }
do
    local saved = json.load_file(CONFIG)
    if type(saved) == "table" then
        for k, v in pairs(cfg) do
            if type(saved[k]) == type(v) then cfg[k] = saved[k] end
        end
    end
end

local found, core = pcall(require, "ascendance.core")
-- Ascendance 1.0.0 moved boost and bracer.
local function part(name)
    local old, m = pcall(require, "ascendance." .. name)
    return old and m or require("ascendance.player.common." .. name)
end
local boost = found and part("boost")
local bracer = found and part("bracer")
if not found then
    log.error("[Dividing Slash] Ascendance not found: " .. tostring(core))
    return
end

local BANK, PATH = 9360, "asc_dividing/motion/asc_dividing_v1.motbank"
local LONG_SWORD = 3
local SPIRIT_III = { 2, 12 } -- app.Wp03Action.cKijinSlash3
local NATIVE = { bank = 20, slash = 212, charge = 320, resume = 110 } -- resume: after its last hit, so none repeats
local CHARGED = 2 -- clip offset of the charged versions
-- Frames of the clips' events, so they must match the clips (`branch` is Rise's frame 40).
local STANDING = { motion = 0, ignite = 22, branch = 40, finish = 140, travel = { 22, 35, 0.35 }, blend = 10 }
local FORWARD = { motion = 1, ignite = 50, branch = 68, finish = 168, travel = { 0, 50, 6 }, blend = 10,
    charged_blend = 16 }
local IGNITE_LATE = 12 -- frames after `ignite` the arm effect may still start
local PENDING_SECONDS = 2.5
local HOLD = 0.18 -- Spirit button held this long: Spirit Charge instead of Spirit Roundslash
local STICK_DEADZONE = 0.2
local FOCUS_TURN = math.rad(12) -- per frame
-- Rise's Dividing Slash is 30 (longsword.rcol set 28). The game's third cut is 19, 34 at full gauge, halved when empty.
local THIRD_CUT, GAME_MVS, RISE_MV = 19, { 19, 34, 9.5, 17 }, 30
-- Focus reach: stops this far before the target, adds at most this much, looks this far ahead
local REACH = { gap = 1.75, extra = 1.5, rate = 0.75, ahead = 12, height = 3.5, cone = 0.85, step = 0.15, every = 0.05 }
local MOVE_LOCK = 84 -- app.HunterDef.CONTINUE_FLAG that stops the hunter's own movement
local NO_MOTION = 4294967295
-- Must match the action guide files.
local GUIDE_SPIRIT_III, GUIDE_DIVIDING = -1476255872, 96030000
local GUIDE_VARIANTS = { [-1893721984] = 96030001, [-1840683648] = 96030002, [-1617475200] = 96030003, [8437] = 96030004,
    [11238] = 96030005, [21896] = 96030006, [762765376] = 96030007, [911617792] = 96030008, [1186424448] = 96030009,
    [1558702592] = 96030010, [1564397952] = 96030011 }
-- Commands a press can stand for, the chords first. A press is kept per family, as the game resolves it.
local FAMILIES = { "ATTACK_SP_00_01", "ATTACK_SP_02", "ATTACK_SP_00", "ATTACK_SP_01", "ATTACK_00_01", "DODGE", "ATTACK_SP",
    "ATTACK_00", "ATTACK_01", "ATTACK_SP_B" }
local SUFFIXES = { "_DELAY", "_LSTICK", "_NAUTRAL", "_NEUTRAL", "_FRONT", "_BACK", "_LEFT", "_RIGHT", "_SUB", "_RELEASE" }
-- Idle and move actions Focus asks for (category 1). They would cut the move off.
local NEUTRAL = { [14] = true, [15] = true, [16] = true, [17] = true, [18] = true, [152] = true, [153] = true, [154] = true }
-- Rise keeps a press this many frames before the follow-ups open: Foresight 10, the sheathes 16, the rest 8.
local PRE_FRAMES = { ATTACK_SP_01 = 10, ATTACK_SP_00_01 = 16, ATTACK_SP_02 = 16 }
local PRE_FRAMES_USUAL = 8

local function method(type_name, signature)
    local td = assert(sdk.find_type_definition(type_name), type_name)
    return assert(td:get_method(signature), type_name .. "." .. signature)
end

local function enum(type_name, field)
    return assert(core.enum(type_name, field), type_name .. "." .. field)
end

local BASE_LAYER = enum("app.AppActionDef.LAYER", "BASE")
local PHASE_NORMAL = enum("app.Wp03Action.cKijinSlash3.PHASE", "NORMAL")
local RIGHT_HAND = enum("app.WeaponDef.OVERWRITE_CONST_TYPE", "R_WEP")
local CROSSFADE = enum("via.motion.InterpolationMode", "CrossFade")
local SMOOTH = enum("via.motion.InterpolationCurve", "Smooth")
local ROUND = enum("app.Wp03Action.ID", "KIJIN_ROUND")
local CHARGE = enum("app.Wp03Action.ID", "KIJIN_CHARGE")
local KEEP_SPIRIT = enum("app.PlayerCommand.TYPE", "KEEP_ATTACK_SP")
local ACTION_ID = sdk.find_type_definition("ace.ACTION_ID")
local CHANGE = "changeMotion(System.UInt32, System.UInt32, System.Single)"
local BLEND = "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, "
    .. "via.motion.InterpolationMode, via.motion.InterpolationCurve)"
local TURN = "turnDirection_MotionSequence(via.vec3, System.Single)"
local ROTATOR = "startAngleYRotator(System.Single, System.Single, app.mcAngleYRotator.SET_TYPE, via.curve.EaseType, System.Boolean)"
local ROOT = "set_ActionRootTransRate(via.vec3)"
local CHECK = "checkNormalCommand(System.Int32)"

local run -- the Dividing Slash in progress
local pending -- armed when Spirit Blade III starts, until its slash motion is set
local ready = false -- the bank is on the hunter's motion
local reported = {}

local function fail(where, err)
    local text = where .. ": " .. tostring(err)
    if not reported[text] then
        reported[text] = true
        log.error("[Dividing Slash] " .. text)
    end
end

-- System.Boolean arguments fill only their low byte.
local function flag(arg) return (sdk.to_int64(arg) & 0xff) ~= 0 end

local function action_of(arg)
    return sdk.get_native_field(arg, ACTION_ID, "_Category"), sdk.get_native_field(arg, ACTION_ID, "_Index")
end

local function long_sword()
    local p = core.player
    return cfg.enabled and p and p.weapon == LONG_SWORD and p or nil
end

local function mine(object)
    local p = long_sword()
    return p and core.same(object, p.hunter) and p or nil
end

local function frame(p) return p.layer:call("get_Frame") end

local function offered(p)
    return p ~= nil and ready and (cfg.always or boost.condition == boost.ON)
end

local function live(p)
    local r = run
    if not r or not p then return false end
    local category, index = core.live_action(p.hunter)
    return category == SPIRIT_III[1] and index == SPIRIT_III[2] and p.layer:call("get_MotionBankID") == BANK
        and core.same(p.hunter:call("get_BaseActionController"):call("get_CurrentAction"), r.action)
end

local function stick_dir(p)
    local v = p.commands and p.commands:get_field("_InputWorldDir")
    local length = v and math.sqrt(v.x * v.x + v.z * v.z)
    if length and length > STICK_DEADZONE then return { x = v.x / length, z = v.z / length } end
end

local function check_bank(p)
    local bank = p.motion:call("findMotionBank", BANK)
    ready = bank ~= nil and bank:call("get_MotionListValid") and not bank:call("get_MotionListEmpty") or false
    if not ready then core.attach_bank(p.motion, PATH, true) end
end

-- ===== steering =====
local steer = {}

function steer.apply(r, p, x, z)
    p.hunter:call(TURN, Vector3f.new(x, 0, z), 180.0)
    r.facing = { x = x, z = z }
end

-- Spirit Blade III starts a turn of its own that would add to ours.
function steer.cancel_native(p)
    local left = p.hunter:call("getAngleYRotatorRemainDeg")
    if left and math.abs(left) > 0.001 then p.hunter:call(ROTATOR, 0.0, 1 / 60, 0, 0, false) end
end

function steer.yaw(p)
    local q = p.hunter:call("get_GameObject"):call("get_Transform"):call("get_Rotation")
    return math.atan(2 * (q.x * q.z + q.w * q.y), 1 - 2 * (q.x * q.x + q.y * q.y))
end

function steer.aim(p)
    local context = p.hunter:call("get_HunterContext")
    if not context or not context:call("get_IsAim") then return end
    local v = p.hunter:call("getAimTurnWpOffsetDir(app.WeaponDef.TYPE)", LONG_SWORD)
    local length = v and math.sqrt(v.x * v.x + v.z * v.z)
    if length and length > 0.0001 then return { x = v.x / length, z = v.z / length } end
end

function steer.begin(r, p)
    if not r.dir then return end
    r.turn_frame, r.turn_sign = 0, 1
    steer.cancel_native(p)
    steer.apply(r, p, r.dir.x, r.dir.z)
end

function steer.active(p)
    local r = run
    local f = r and r.dir and live(p) and not p.paused and frame(p)
    return f and f < r.clip.finish and r or nil, f
end

function steer.update(p)
    local r, f = steer.active(p)
    if not r or f <= r.turn_frame then return end
    steer.cancel_native(p)
    local step = math.min(f - r.turn_frame, 4)
    r.turn_frame = f
    local aim = f >= 2 and steer.aim(p)
    if not aim then
        local d = f < 2 and r.dir or r.facing or r.dir
        steer.apply(r, p, d.x, d.z)
        return
    end
    local yaw = steer.yaw(p)
    local delta = math.atan(math.sin(math.atan(aim.x, aim.z) - yaw), math.cos(math.atan(aim.x, aim.z) - yaw))
    if math.abs(math.abs(delta) - math.pi) < 0.00001 then delta = r.turn_sign * math.pi end -- straight behind: keep the side
    if math.abs(delta) > 0.00001 then r.turn_sign = delta < 0 and -1 or 1 end
    local next_yaw = yaw + math.max(-FOCUS_TURN * step, math.min(FOCUS_TURN * step, delta))
    steer.apply(r, p, math.sin(next_yaw), math.cos(next_yaw))
end

-- Only our own turn is switched off; one the game set since stays.
function steer.finish(r, p)
    local f = r.facing
    local d = f and p.hunter:get_field("_ActionTurnDirectionDir")
    if d and math.abs(d.x - f.x) < 0.00001 and math.abs(d.z - f.z) < 0.00001
        and math.abs(p.hunter:get_field("_ActionTurnDirectionDeg") - 180) < 0.00001 then
        p.hunter:call("disableActionTurnDirection")
    end
end

-- ===== Focus reach =====
local reach = {}

function reach.restore(r, p)
    local set = r.root
    r.root = nil
    local v = set and p.hunter:call("get_ActionRootTransRate")
    if v and math.abs(v.x - set.to.x) < 0.00001 and math.abs(v.y - set.to.y) < 0.00001 and math.abs(v.z - set.to.z) < 0.00001 then
        p.hunter:call(ROOT, set.from)
    end
end

-- How much faster the root may move: 1 = as the clip has it.
function reach.wanted(p, left, total, rate)
    local context = p.hunter:call("get_HunterContext")
    if not context or not context:call("get_IsAim") or p.hunter:call("checkHunterContinueFlag(app.HunterDef.CONTINUE_FLAG)", MOVE_LOCK) then
        return 1
    end
    local sight = p.hunter:call("get_SightController")
    if not sight or not sight:call("get_IsTargetFound") or not sight:call("get_IsTargetDamage") then return 1 end
    local target = sight:call("get_SightPos")
    local transform = p.hunter:call("get_GameObject"):call("get_Transform")
    local pos, q = transform:call("get_Position"), transform:call("get_Rotation")
    local fx, fz = 2 * (q.x * q.z + q.w * q.y), 1 - 2 * (q.x * q.x + q.y * q.y)
    local dx, dz = target.x - pos.x, target.z - pos.z
    local distance = math.sqrt(dx * dx + dz * dz)
    local ahead = dx * fx + dz * fz
    if distance < 0.001 or distance > REACH.ahead or math.abs(target.y - pos.y) > REACH.height or ahead / distance < REACH.cone then
        return 1
    end
    -- the clip's own travel counts, so both together stop short of the target
    local most = math.min(REACH.rate, REACH.extra / total)
    return 1 + math.max(0, math.min(most, (ahead - REACH.gap) / math.max(0.05, left * rate) - 1))
end

function reach.update(r, p)
    local from, to, total = table.unpack(r.clip.travel)
    local f = frame(p)
    if p.paused or f < from or f >= to then return end
    local native = p.hunter:call("get_ActionRootTransRate")
    if not native or native.z <= 0 then return end
    local t = r.reach
    if not t or f < t.frame then
        t = { frame = f, rate = 1 }
        r.reach = t
    end
    local u = (f - from) / (to - from)
    local left = total * (1 - u * u * (3 - 2 * u))
    if os.clock() >= (t.next or 0) then
        t.next = os.clock() + REACH.every
        t.wanted = reach.wanted(p, left, total, native.z)
    end
    local limit = math.max(0, f - t.frame) * REACH.step
    t.rate = t.rate + math.max(-limit, math.min(limit, (t.wanted or 1) - t.rate))
    t.frame = f
    if math.abs(t.rate - 1) < 0.00001 then return end
    r.root = { from = Vector3f.new(native.x, native.y, native.z), to = Vector3f.new(native.x, native.y, native.z * t.rate) }
    p.hunter:call(ROOT, r.root.to)
end

-- ===== the move =====
-- The bank's clips carry no draw state, so the sword is put in the right hand for this move only.
local function hold_weapon(weapon)
    local r = run
    if not r or not core.same(weapon, r.weapon) then return end
    weapon:set_field("_OverwriteWpConstType", RIGHT_HAND)
    weapon:set_field("_MotSeqDrawOff", false)
    weapon:call("set_IsAttachToHand", true)
    local layer = r.weapon_layer
    if r.weapon_motion ~= NO_MOTION and (layer:call("get_MotionBankID") ~= r.weapon_bank
        or layer:call("get_MotionID") ~= r.weapon_motion) then
        layer:call(CHANGE, r.weapon_bank, r.weapon_motion, 0.0)
    end
end

local function finish(restore)
    local r, p = run, core.player
    run = nil
    if not r or not p or not core.same(p.hunter, r.hunter) then return end
    reach.restore(r, p)
    steer.finish(r, p)
    if restore and r.action and core.same(p.hunter:call("get_BaseActionController"):call("get_CurrentAction"), r.action)
        and p.layer:call("get_MotionBankID") == BANK then
        p.layer:call(CHANGE, NATIVE.bank, NATIVE.slash, NATIVE.resume)
    end
    local w = r.weapon
    if w:get_field("_OverwriteWpConstType") == RIGHT_HAND then w:set_field("_OverwriteWpConstType", r.const) end
    if w:get_field("_MotSeqDrawOff") == false then w:set_field("_MotSeqDrawOff", r.draw_off) end
end

local function begin(action, p)
    local clip = pending.dir and FORWARD or STANDING
    local weapon = assert(p.hunter:call("get_Weapon"), "no weapon")
    local weapon_layer = weapon:call("get_MotionComponent"):call("getLayer", 0)
    run = {
        hunter = p.hunter, action = action, clip = clip, dir = pending.dir, clock = 0, weapon = weapon,
        const = weapon:get_field("_OverwriteWpConstType"), draw_off = weapon:get_field("_MotSeqDrawOff"),
        weapon_layer = weapon_layer, weapon_bank = weapon_layer:call("get_MotionBankID"),
        weapon_motion = weapon_layer:call("get_MotionID"),
    }
    local charged = pending.charged
    local blend = charged and clip.charged_blend or clip.blend
    pending = nil
    p.layer:call(BLEND, BANK, clip.motion + (charged and CHARGED or 0), 0.0, blend, CROSSFADE, SMOOTH)
    steer.begin(run, p)
    hold_weapon(weapon)
end

-- Out of the charge the game plays the charge's motion before its slash, so the charged clip replaces both.
local function start(action)
    local p = long_sword()
    if not pending or run or not p or p.layer:call("get_MotionBankID") ~= NATIVE.bank then return end
    local motion = p.layer:call("get_MotionID")
    if motion == NATIVE.charge and not pending.charged then
        pending.charged = true -- setSlashMot calls back here
        action:call("setSlashMot")
        action:set_field("_Phase", PHASE_NORMAL)
        begin(action, p)
    elseif motion == NATIVE.slash then
        begin(action, p)
    end
end

-- ===== presses =====
local press = { family = {}, members = {}, transient = {}, first = {} }

function press.install()
    local by_name = {}
    for _, field in ipairs(sdk.find_type_definition("app.PlayerCommand.TYPE"):get_fields()) do
        if field:is_static() then by_name[field:get_name()] = field:get_data(nil) end
    end
    local wanted = {}
    for _, name in ipairs(FAMILIES) do
        wanted[name] = true
        press.members[name] = {}
    end
    for name, id in pairs(by_name) do
        local base = name:gsub("^KEEP_", "")
        for _, suffix in ipairs(SUFFIXES) do
            if base:sub(-#suffix) == suffix then
                base = base:sub(1, -#suffix - 1)
                break
            end
        end
        if name == "DODGE_ATTACK_03" then base = "ATTACK_SP_02" end -- the pad's sheathe chord
        if wanted[base] then
            press.family[id] = base
            press.transient[id] = name:find("^KEEP_") ~= nil or name:find("_RELEASE$") ~= nil
            if not press.transient[id] then table.insert(press.members[base], id) end
        end
    end
    for _, name in ipairs(FAMILIES) do press.first[name] = by_name[name] end
end

-- A new press replaces the kept one. One made before Rise's input window blocks its family until the next press.
function press.poll(r, p)
    if not p.commands or p.paused then return end
    for _, name in ipairs(FAMILIES) do
        if p.commands:call(CHECK, press.first[name]) then
            r.press = { family = name, at = r.clock, early = frame(p) < r.clip.branch - (PRE_FRAMES[name] or PRE_FRAMES_USUAL), ids = {} }
            break
        end
    end
    local kept = r.press
    if kept and not kept.early and not next(kept.ids) then
        for _, id in ipairs(press.members[kept.family]) do
            if p.commands:call(CHECK, id) then kept.ids[id] = true end
        end
    end
end

function press.spirit(r, p)
    if not core.keep(p, "KEEP_ATTACK_SP") then return "tap" end
    return r.clock - r.press.at >= HOLD and "charge" or "wait"
end

-- The game's answer to "is this command given now", or nil to leave it.
function press.verdict(p, command, native)
    local r, family = run, press.family[command]
    local kept = r and r.press
    if not family or not kept then return nil end
    if kept.early or kept.family ~= family then return false end
    if native and not press.transient[command] then kept.ids[command] = true end
    if frame(p) < r.clip.branch then return false end
    if family == "ATTACK_SP" then
        local spirit = press.spirit(r, p)
        if command == KEEP_SPIRIT then return spirit == "charge" and native end
        if not press.transient[command] and spirit ~= "tap" then return false end
    end
    if press.transient[command] then return native end
    return kept.ids[command] == true or nil
end

local function refused(p, category, index)
    local r = run
    if r and category == 2 and (index == ROUND or index == CHARGE) then
        press.poll(r, p)
        local kept = r.press
        if index == CHARGE and kept then return frame(p) < r.clip.branch or press.spirit(r, p) ~= "charge" end
        if kept and kept.family == "ATTACK_SP" and press.spirit(r, p) ~= "tap" then return true end
        if kept and kept.family == "ATTACK_SP_02" then return true end -- the sheathe chord, not its Spirit press
    end
    if category == 1 and NEUTRAL[index] then
        return pending ~= nil or r ~= nil and frame(p) < r.clip.finish
    end
    return false
end

-- ===== hits =====
local hits = { copies = {}, slot = 0 }

local function third_cut_attack(hit)
    local attack = hit and hit:get_field("<AttackData>k__BackingField")
    if attack and attack:get_type_definition():get_full_name() == "app.cAttackParamPl"
        and attack:get_field("_OriginalAttack") == THIRD_CUT then
        return attack
    end
end

function hits.third_cut(hit)
    if cfg.damage ~= RISE_DAMAGE or not live(long_sword()) then return nil end
    return third_cut_attack(hit)
end

-- One line per third cut in re2_framework_log.txt, so the two damage modes can be compared after a test.
function hits.log_cut(hit, ratio)
    local attack = third_cut_attack(hit)
    if not attack then return end
    local mv = attack:get_field("_Attack")
    log.info(string.format("[Dividing Slash] third cut, %s mode, motion value %s -> %s",
        DAMAGE_MODES[cfg.damage], mv, ratio and mv * ratio or mv))
end

-- Only a motion value the game itself gives the cut is changed, so another mod's value is left alone.
function hits.ratio(attack)
    local mv = attack:get_field("_Attack")
    for _, game_mv in ipairs(GAME_MVS) do
        if mv == game_mv then return RISE_MV / mv end
    end
end

-- The hit's attack data is shared by every hit of the move, so a copy is changed and kept until the hit is done.
function hits.swap(hit, attack, change, alias)
    local copy = attack:call("MemberwiseClone()"):add_ref()
    change(copy)
    local aliased = alias and core.same(hit:get_field("<DamageAttackData>k__BackingField"), attack)
    hit:set_field("<AttackData>k__BackingField", copy)
    if aliased then hit:set_field("<DamageAttackData>k__BackingField", copy) end
    hits.slot = hits.slot % 64 + 1
    hits.copies[hits.slot] = copy
    return copy
end

-- ===== Action Guide =====
local guide = {}
-- Rise's name for the move per language (via.Language), keyed by the first half of the name's text id in the guide files
local GUIDE_TEXT = {
    [5309912184787879813] = { [0] = "一文字斬り", [1] = "Dividing Slash", [2] = "Attaque cruelle", [3] = "Taglio separatore",
        [4] = "Teilender Hieb", [5] = "Tajo divisor", [6] = "Разделяющий удар", [7] = "Dzielące cięcie", [10] = "Corte Divisor",
        [11] = "일자베기", [12] = "一字斬", [13] = "一字斩", [21] = "الضربة القاسمة", [32] = "Tajo divisor" },
}
local GUIDE_ROWS, GUIDE_NAMES = "app.user_data.ActionGuideData_Wp03", "app.user_data.ActionGuideData_Wp03Name"
local guide_own = {}

local function guide_own_id(id) return id >= GUIDE_DIVIDING and id < GUIDE_DIVIDING + 1000 end

-- A guide file fills its rows a frame after the first request, and only while something holds it.
local function guide_file(kind, path)
    if guide_own[kind] then return guide_own[kind] end
    local file = sdk.create_userdata(kind, path)
    if not guide_own[path] then guide_own[path] = file:add_ref() end
    if file:get_field("_Values") then guide_own[kind] = file end
    return guide_own[kind]
end

local function guide_add_names(live_names, own_names)
    local live, own = live_names:get_field("_Values"), own_names:get_field("_Values")
    local count, known, added = live:get_size(), {}, {}
    for i = 0, count - 1 do known[live:get_element(i):get_field("_Action")] = true end
    for i = 0, own:get_size() - 1 do
        local id = own:get_element(i):get_field("_Action")
        if guide_own_id(id) and not known[id] then
            local name = own:get_element(i):call("MemberwiseClone"):add_ref()
            name:set_field("_Index", count + #added)
            added[#added + 1] = name
        end
    end
    if #added == 0 then return end
    local grown = sdk.create_managed_array(sdk.find_type_definition("ace.user_data.ExcelUserData.cData"), count + #added):add_ref()
    for i = 0, count - 1 do grown[i] = live:get_element(i) end
    for i, name in ipairs(added) do grown[count + i - 1] = name end
    live_names:set_field("_Values", grown)
end

-- A move's rows go into the table the game holds. A row of another move into one of the script's is added to that move.
local function guide_add_rows(live, own_rows)
    local rows, own = own_rows:get_field("_Values"), own_rows:get_field("ActionGuideIDToTransitionActionList")
    local added = {}
    for i = 0, rows:get_size() - 1 do
        local row = rows:get_element(i)
        local id = row:get_field("_Action")
        if guide_own_id(id) then
            if not added[id] then
                added[id] = true
                live:call("set_Item", id, own:call("get_Item", id))
            end
        elseif not added[id] and live:call("ContainsKey", id) then
            added[id] = true
            local into, from = live:call("get_Item", id), own:call("get_Item", id)
            for j = 0, from:call("get_Count") - 1 do
                local cached = from:call("get_Item", j)
                if guide_own_id(cached:get_field("Data"):get_field("_TransitionAction")) then into:call("Add", cached) end
            end
        end
    end
end

-- The rows and names come from the script's own files and go into the tables the game holds, Ascendance's or its own.
function guide.rows_loaded()
    local setting = sdk.get_managed_singleton("app.VariousDataManager"):call("get_Setting"):call("get_ActionGuideSetting")
    local live = setting:get_field("_ActionGuideData_Wp03"):get_field("ActionGuideIDToTransitionActionList")
    if live:call("get_Count") == 0 then return false end
    local own_names = guide_file(GUIDE_NAMES, "asc_dividing/guide/actionguidedata_wp03name.user")
    local own_rows = guide_file(GUIDE_ROWS, "asc_dividing/guide/actionguidedata_wp03.user")
    if not own_names or not own_rows then return false end
    local live_names = setting:get_field("_ActionGuideName_Wp03")
    if live_names:get_address() ~= guide_own.names_in then
        guide_add_names(live_names, own_names)
        -- The game's own init gives each row its next move's position in the name table it is handed.
        own_rows:call("init(" .. GUIDE_NAMES .. ")", live_names)
        guide_own.names_in = live_names:get_address()
    end
    if not live:call("ContainsKey", GUIDE_DIVIDING) then guide_add_rows(live, own_rows) end
    return true
end

-- Ascendance hides some rows of a move by its id; the variants and Dividing Slash follow the rules of the moves they copy.
function guide.share_rules()
    local data = package.loaded["ascendance.data.wp03"]
    local rules = data and data.guide and data.guide.conditional
    if not rules then return end
    rules[GUIDE_DIVIDING] = rules[GUIDE_DIVIDING] or rules[GUIDE_SPIRIT_III]
    for id, variant in pairs(GUIDE_VARIANTS) do rules[variant] = rules[variant] or rules[id] end
end

-- ===== hooks =====
local function hook(type_name, signature, pre, post)
    sdk.hook(method(type_name, signature), pre, post or function(ret) return ret end)
end

-- Wilds has no text for Rise's move name, so it is written into the guide's text fields after the game sets them.
function guide.name_text()
    local gui, gui_type = sdk.get_native_singleton("via.gui.GUISystem"), sdk.find_type_definition("via.gui.GUISystem")
    local field, names
    hook("app.GUIBaseApp", "setMessageApp(via.gui.Text, System.Guid, System.Func`2<System.String,System.String>)", function(args)
        names = GUIDE_TEXT[sdk.to_valuetype(args[4], "System.Guid"):read_qword(0)]
        field = names and sdk.to_managed_object(args[3])
    end, function(ret)
        if names then
            field:call("set_Message(System.String)", names[sdk.call_native_func(gui, gui_type, "get_MessageLanguage")] or names[1])
            names = nil
        end
        return ret
    end)
end

function guide.convert(id)
    if not guide.rows_loaded() then return nil end
    if id == GUIDE_SPIRIT_III then return (run or pending) and long_sword() and GUIDE_DIVIDING or nil end
    local variant = GUIDE_VARIANTS[id]
    return variant and offered(long_sword()) and variant or nil
end

local function guarded(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        fail(where, err)
        pcall(finish, true)
    end
    return ok and err
end

local function after(type_name, signature, fn)
    local key = "dividing " .. type_name .. signature
    hook(type_name, signature, function(args)
        thread.get_hook_storage()[key] = sdk.to_managed_object(args[2])
    end, function(ret)
        local st = thread.get_hook_storage()
        local object = st and st[key]
        if object then
            st[key] = nil
            guarded(type_name, fn, object)
        end
        return ret
    end)
end

local function on_enter(args)
    local p = mine(sdk.to_managed_object(args[2]))
    if not p then return end
    finish(false)
    pending = nil
    local category, index = action_of(args[3])
    if category == SPIRIT_III[1] and index == SPIRIT_III[2] and offered(p) then
        -- before doEnter: Focus can queue a neutral action inside it
        pending = { dir = stick_dir(p), expires = os.clock() + PENDING_SECONDS }
    end
end

local function on_request(args)
    local st = thread.get_hook_storage()
    st.dividing_refused = nil
    local p = (run or pending) and mine(sdk.to_managed_object(args[2]))
    if not p or sdk.to_int64(args[3]) ~= BASE_LAYER or flag(args[5]) then return end
    local category, index = action_of(args[4])
    if guarded("request", refused, p, category, index) then
        st.dividing_refused = true
        return sdk.PreHookResult.SKIP_ORIGINAL
    end
end

local function on_request_done(ret)
    local st = thread.get_hook_storage()
    if st and st.dividing_refused then
        st.dividing_refused = nil
        return sdk.to_ptr(false)
    end
    return ret
end

-- The game asks this for every command of every hunter, so it is hooked only once the move has been used.
local commands_hooked = false

local function hook_commands()
    if commands_hooked then return end
    commands_hooked = true
    local signature = "checkCommandResult(app.cPlayerBTableCommandWork, app.HunterDef.BTABLE_COMMAND_OPTION, app.PlayerCommand.TYPE)"
    hook("app.PlayerUtil", signature, function(args)
        local st = thread.get_hook_storage()
        st.dividing_command = nil
        if not run then return end
        local work = sdk.to_managed_object(args[2])
        if work and work:call("get_ActionLayer") == BASE_LAYER and mine(work:call("get_Character")) then
            st.dividing_command = sdk.to_int64(args[4]) & 0xffffffff
        end
    end, function(ret)
        local st = thread.get_hook_storage()
        local command = st and st.dividing_command
        if not command then return ret end
        st.dividing_command = nil
        local p = long_sword()
        if not live(p) then return ret end
        local ok, verdict = pcall(press.verdict, p, command, flag(ret))
        if not ok then
            fail("command", verdict)
            return ret
        end
        if verdict == nil then return ret end
        return sdk.to_ptr(verdict)
    end)
end

local function install()
    press.install()
    guide.share_rules()
    guide.name_text()
    hook("app.HunterCharacter", "doBaseActionEnter(ace.ACTION_ID)", function(args) guarded("action entry", on_enter, args) end)
    for _, name in ipairs({ "changeActionRequest", "changeActionRequestWithDamageCheck" }) do
        hook("app.HunterCharacter", name .. "(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)", on_request,
            on_request_done)
    end
    for _, name in ipairs({ "doEnter", "setSlashMot" }) do
        after("app.Wp03Action.cKijinSlash3", name, function(action)
            if pending then
                start(action)
                if run then hook_commands() end
            end
        end)
    end
    hook("app.Wp03Action.cKijinSlash3", "doUpdate", function()
        local p = run and long_sword()
        if live(p) then guarded("reach", reach.restore, run, p) end
    end, function(ret)
        local p = run and long_sword()
        if live(p) then
            guarded("reach", reach.update, run, p)
            guarded("steering", steer.update, p)
        end
        return ret
    end)
    after("app.Weapon", "doWeaponVisualTrack", function(weapon) if run then hold_weapon(weapon) end end)
    hook("app.Weapon", "constraint(System.Boolean)", function(args)
        if run then guarded("weapon", hold_weapon, sdk.to_managed_object(args[2])) end
    end)
    -- the game's Focus turn would undo the forward direction and our Focus steering
    for _, name in ipairs({ "rotateAimTurnLook(System.Single)", "rotateAimTurnLook_WpOffset(System.Single)" }) do
        hook("app.HunterCharacter", name, function(args)
            local p = run and mine(sdk.to_managed_object(args[2]))
            if not p then return end
            local r, f = steer.active(p)
            if r and (f < 2 or steer.aim(p)) then return sdk.PreHookResult.SKIP_ORIGINAL end
        end)
    end
    hook("app.HunterCharacter", "makeActualAttackParam(app.HitInfo, System.Boolean)", function(args)
        local st = thread.get_hook_storage()
        st.dividing_hit = nil
        if not run or not mine(sdk.to_managed_object(args[2])) then return end
        local hit = sdk.to_managed_object(args[3])
        local attack = hits.third_cut(hit)
        local ratio = attack and hits.ratio(attack)
        if ratio then st.dividing_hit = { hit = hit, ratio = ratio } end
        hits.log_cut(hit, ratio)
    end, function(ret)
        local st = thread.get_hook_storage()
        local c = st and st.dividing_hit
        if not c then return ret end
        st.dividing_hit = nil
        local attack = c.hit:get_field("<AttackData>k__BackingField")
        guarded("damage", hits.swap, c.hit, attack, function(copy) copy:set_field("_Attack", attack:get_field("_Attack") * c.ratio) end, true)
        return ret
    end)
    hook("app.GUIActionGuideParamGetter", "getConvertPLActionGuideID", function(args)
        thread.get_hook_storage().dividing_guide = args[2]
    end, function(ret)
        local st = thread.get_hook_storage()
        local param = st and st.dividing_guide and sdk.to_managed_object(st.dividing_guide)
        if param then
            st.dividing_guide = nil
            local id = guarded("guide", guide.convert, param:get_field("ActionGuideID"))
            if id then param:set_field("ActionGuideID", id) end
        end
        return ret
    end)
    return true
end

local function update(p)
    check_bank(p)
    if pending then
        local category, index = core.live_action(p.hunter)
        if category == SPIRIT_III[1] and index == SPIRIT_III[2] then
            start(p.hunter:call("get_BaseActionController"):call("get_CurrentAction"))
            if run then hook_commands() end
        end
        if pending and os.clock() > pending.expires then pending = nil end
    end
    local r = run
    if not r then return end
    if not live(p) then
        finish(false)
        return
    end
    if p.paused then return end
    r.clock = r.clock + (p.seconds or 0)
    press.poll(r, p)
    local f = frame(p)
    if not r.ignited and f >= r.clip.ignite then
        r.ignited = true
        if f <= r.clip.ignite + IGNITE_LATE and boost.condition == boost.ON then bracer.effect("PL_GAUNTLET_BOOST_TRIGGER") end
    end
end

local installed = guarded("install", install)

re.on_application_entry("UpdateBehavior", function()
    if not installed then return end
    local p = long_sword()
    if not p then
        if run or pending then
            guarded("stop", finish, true)
            pending = nil
        end
        return
    end
    guarded("update", update, p)
end)

re.on_script_reset(function()
    pcall(finish, true)
end)

re.on_draw_ui(function()
    if not imgui.tree_node("Dividing Slash (Ascendance)") then return end
    local changed, value = imgui.checkbox("Enabled", cfg.enabled)
    if changed then cfg.enabled = value end
    local changed_always, always = imgui.checkbox("Always, not only during Boost", cfg.always)
    if changed_always then cfg.always = always end
    local changed_damage, damage = imgui.combo("Damage", cfg.damage, DAMAGE_MODES)
    if changed_damage then cfg.damage = damage end
    if changed or changed_always or changed_damage then json.dump_file(CONFIG, cfg) end
    imgui.text(ready and "Animations loaded." or "Animations load with a Long Sword drawn.")
    imgui.tree_pop()
end)
