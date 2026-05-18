-- src/systems/combat/SkillSystem.lua
-- ============================================================
--  SkillSystem — Singleton quản lý toàn bộ dữ liệu kỹ năng
--
--  Vai trò:
--    Load player_skills.json MỘT LẦN duy nhất khi game khởi động,
--    cung cấp API sạch cho PlayerAbilities, ComboTracker, v.v.
--
--  Cách dùng:
--    local SkillSystem = require 'src.systems.combat.SkillSystem'
--    local ss = SkillSystem.getInstance()
--    local meleeDmg = ss:get("melee.base.damage.base")   --> 35
--    local scaling  = ss:getScaling("melee_base", 3)
-- ============================================================

local class = require 'libs.middleclass.middleclass'
local SkillSystem = class('SkillSystem')

-- ── Singleton ────────────────────────────────────────────────
-- Chỉ có 1 instance trong toàn bộ game (tạo khi gọi đầu tiên)
SkillSystem._instance = nil

function SkillSystem.getInstance()
    if not SkillSystem._instance then
        SkillSystem._instance = SkillSystem()
    end
    return SkillSystem._instance
end

-- ────────────────────────────────────────────────────────────
--  CONSTRUCTOR
-- ────────────────────────────────────────────────────────────

function SkillSystem:initialize()
    -- _data: toàn bộ JSON đã parse (dùng cho getRaw())
    self._data       = nil
    -- _skillIndex: bảng tra nhanh { [skillId] = data }
    -- Ví dụ: { ["melee_base"] = {...}, ["ranged_slash_wave"] = {...} }
    self._skillIndex = {}
    -- _cooldowns: { [entityId] = { [skillId] = timerSeconds } }
    self._cooldowns  = {}

    self:_loadData()
end

-- ────────────────────────────────────────────────────────────
--  LOAD JSON
-- ────────────────────────────────────────────────────────────

-- Load player_skills.json và build index.
-- Dùng pcall để log lỗi rõ ràng thay vì crash im lặng.
function SkillSystem:_loadData()
    local ok, result = pcall(function()
        local json    = require 'libs.json'
        local content = love.filesystem.read('assets/data/skills/player_skills.json')
        if not content then
            error("File not found: assets/data/skills/player_skills.json")
        end
        return json.decode(content)
    end)

    if ok and result then
        self._data = result
        self:_buildIndex()
        print("[SkillSystem] OK — player_skills.json loaded and indexed")
    else
        -- Log lỗi chi tiết để dễ debug
        print("[SkillSystem] ERROR — Cannot load player_skills.json")
        print("[SkillSystem] Reason: " .. tostring(result))
        print("[SkillSystem] Using empty data — skills will not work correctly!")
        self._data = {}
    end
end

-- Build bảng tra nhanh từ cấu trúc JSON.
-- Mỗi skill có một ID duy nhất để lookup O(1).
function SkillSystem:_buildIndex()
    local d = self._data

    -- melee.base → id = "melee_base"
    if d.melee and d.melee.base then
        self._skillIndex["melee_base"] = d.melee.base
    end

    -- ranged.slash_wave, ranged.charged_beam, v.v.
    -- Mỗi skill trong ranged phải có field "id"
    if d.ranged then
        for key, skill in pairs(d.ranged) do
            if type(skill) == "table" and skill.id then
                self._skillIndex[skill.id] = skill
                print("[SkillSystem] Indexed ranged skill: " .. skill.id)
            end
        end
    end

    -- bomb.base → id = "bomb_base"
    if d.bomb and d.bomb.base then
        self._skillIndex["bomb_base"] = d.bomb.base
    end

    print("[SkillSystem] Index built — " .. #self._skillIndex .. " skills")
end

-- ────────────────────────────────────────────────────────────
--  PUBLIC: Đọc data
-- ────────────────────────────────────────────────────────────

-- Lấy toàn bộ data block của một skill theo id.
-- Ví dụ: getSkill("melee_base") → { damage={base=35,...}, cooldown=0.35, ... }
-- Trả về nil nếu không tìm thấy.
function SkillSystem:getSkill(skillId)
    return self._skillIndex[skillId]
end

-- Lấy scaling data theo power level.
-- Chỉ hoạt động cho melee_base (có bảng power_scaling).
-- Ví dụ: getScaling("melee_base", 3) → { damageMult=1.55, cooldown=0.27, comboEnabled=true }
function SkillSystem:getScaling(skillId, powerLevel)
    if not self._data.melee then return {} end
    local ps = self._data.melee.power_scaling
    if not ps then return {} end
    -- Dùng tostring vì JSON key luôn là string ("1", "2", "3", "4")
    return ps[tostring(powerLevel)] or ps["1"] or {}
end

-- Shortcut đọc nested path bằng dot-notation.
-- Ví dụ: ss:get("melee.base.swing_animation.duration") → 0.18
-- Trả về nil nếu path không tồn tại (không crash).
function SkillSystem:get(path)
    local node = self._data
    for part in path:gmatch("[^%.]+") do
        if type(node) ~= "table" then return nil end
        node = node[part]
    end
    return node
end

-- Kiểm tra điều kiện sử dụng skill có thỏa không.
-- entity cần có: .abilities.powerLevel, .isFocused
function SkillSystem:canUse(entity, skillId)
    local skill = self:getSkill(skillId)
    if not skill or not skill.condition then return true end

    local cond = skill.condition
    if cond.type == "always" then return true end

    if cond.type == "power_level" then
        local lvl = entity.abilities and entity.abilities.powerLevel or 1
        if lvl < (cond.minLevel or 1) then return false end
        -- extraCond: "focus_mode" → cần đang giữ Shift
        if cond.extraCond == "focus_mode" and not entity.isFocused then
            return false
        end
        return true
    end

    return true
end

-- Trả về raw JSON (tương thích ngược với code dùng _skillData)
function SkillSystem:getRaw()
    return self._data
end

-- ────────────────────────────────────────────────────────────
--  PUBLIC: Cooldown management
-- ────────────────────────────────────────────────────────────

-- Bắt đầu đếm cooldown cho một skill của entity.
-- overrideDuration: truyền vào để ghi đè duration từ JSON
function SkillSystem:startCooldown(entity, skillId, overrideDuration)
    local id = entity.id or tostring(entity)
    if not self._cooldowns[id] then self._cooldowns[id] = {} end
    local skill = self:getSkill(skillId)
    local dur   = overrideDuration
               or (skill and skill.fire and skill.fire.cooldown)
               or (skill and skill.cooldown)
               or 0
    self._cooldowns[id][skillId] = dur
end

-- Đếm ngược cooldown mỗi frame. Gọi từ entity:update(dt).
function SkillSystem:updateCooldowns(dt, entity)
    local id = entity.id or tostring(entity)
    if not self._cooldowns[id] then return end
    for skillId, timer in pairs(self._cooldowns[id]) do
        self._cooldowns[id][skillId] = math.max(0, timer - dt)
    end
end

-- Trả về [0..1] để vẽ cooldown indicator.
-- 0 = sẵn sàng, 1 = vừa mới dùng (đang hồi)
function SkillSystem:getCooldownRatio(entity, skillId)
    local id = entity.id or tostring(entity)
    if not self._cooldowns[id] then return 0 end
    local timer = self._cooldowns[id][skillId] or 0
    local skill = self:getSkill(skillId)
    local total = (skill and skill.fire and skill.fire.cooldown)
               or (skill and skill.cooldown) or 1
    return total > 0 and (timer / total) or 0
end

-- ────────────────────────────────────────────────────────────

return SkillSystem
