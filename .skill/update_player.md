Đây là kế hoạch đầy đủ, chi tiết nhất có thể dựa trên toàn bộ codebase hiện tại:

KẾ HOẠCH TỔNG THỂ — TOÀN BỘ THAY ĐỔI

TỔNG QUAN KIẾN TRÚC HIỆN TẠI
Trước khi liệt kê thay đổi, cần hiểu rõ luồng hiện tại:
main.lua
  → BattleScreen
      → CombatManager
          → Player (→ PlayerStates → PlayerAbilities)
          → Boss (→ BossPhaseManager)
          → BulletManager
          → CollisionSystem
          → DamageSystem (→ DamageCalculator)
3 file trống hiện tại (ComboTracker, SkillSystem, StatusEffects) không được require ở bất kỳ đâu → thêm vào sẽ không phá vỡ bất cứ thứ gì, chỉ cần kết nối đúng chỗ.

PHẦN 1 — VIẾT MỚI: SkillSystem.lua
Vì sao cần?
Hiện tại PlayerAbilities.lua đang tự load JSON và tự đọc nested path như self._skillData.melee.power_scaling[tostring(level)].cooldown. Điều này có 3 vấn đề:

Nếu JSON thay đổi cấu trúc, phải sửa ở nhiều chỗ trong PlayerAbilities
ComboTracker và StatusEffects cũng cần đọc data từ JSON nhưng không có tầng trung gian
Cooldown management đang bị trộn lẫn giữa PlayerAbilities và các field riêng lẻ

File tạo mới
src/systems/combat/SkillSystem.lua
lua-- src/systems/combat/SkillSystem.lua
-- Singleton: SkillSystem.getInstance() trả về 1 instance duy nhất
-- Load player_skills.json một lần, cung cấp API sạch cho toàn game

local class = require 'libs.middleclass.middleclass'
local SkillSystem = class('SkillSystem')

-- ── Singleton ────────────────────────────────────────────────
SkillSystem._instance = nil

function SkillSystem.getInstance()
    if not SkillSystem._instance then
        SkillSystem._instance = SkillSystem()
    end
    return SkillSystem._instance
end

function SkillSystem:initialize()
    self._data       = nil   -- raw JSON
    self._skillIndex = {}    -- { [id] = data } lookup O(1)
    self._cooldowns  = {}    -- { [entityId] = { [skillId] = timer } }
    self:_loadData()
end

-- Load và index JSON
function SkillSystem:_loadData()
    local ok, result = pcall(function()
        local json    = require 'libs.json'
        local content = love.filesystem.read('assets/data/skills/player_skills.json')
        return json.decode(content)
    end)
    if ok then
        self._data = result
        self:_buildIndex()
        print("[SkillSystem] Loaded OK")
    else
        print("[SkillSystem] ERROR loading JSON: " .. tostring(result))
        self._data = {}
    end
end

-- Build flat index từ id fields trong JSON
function SkillSystem:_buildIndex()
    -- melee.base → id = "melee_base"
    if self._data.melee and self._data.melee.base then
        self._skillIndex["melee_base"] = self._data.melee.base
    end
    -- ranged.slash_wave → id = "ranged_slash_wave"
    if self._data.ranged then
        for key, skill in pairs(self._data.ranged) do
            if type(skill) == "table" and skill.id then
                self._skillIndex[skill.id] = skill
            end
        end
    end
    -- bomb.base
    if self._data.bomb and self._data.bomb.base then
        self._skillIndex["bomb_base"] = self._data.bomb.base
    end
end

-- Lấy toàn bộ data block của một skill theo id
-- Ví dụ: getSkill("melee_base") → { damage={base=35,...}, cooldown=0.35, ... }
function SkillSystem:getSkill(skillId)
    return self._skillIndex[skillId]
end

-- Lấy scaling data theo power level
-- Ví dụ: getScaling("melee_base", 3) → { damageMult=1.55, cooldown=0.27, comboEnabled=true, ... }
function SkillSystem:getScaling(skillId, powerLevel)
    local skill = self:getSkill(skillId)
    if not skill then return {} end
    -- melee dùng power_scaling sub-table
    local ps = self._data.melee and self._data.melee.power_scaling
    if ps then
        return ps[tostring(powerLevel)] or ps["1"] or {}
    end
    return {}
end

-- Kiểm tra condition của skill có thỏa không
-- entity cần có: .abilities.powerLevel, .isFocused
function SkillSystem:canUse(entity, skillId)
    local skill = self:getSkill(skillId)
    if not skill or not skill.condition then return true end
    local cond = skill.condition
    if cond.type == "always" then return true end
    if cond.type == "power_level" then
        local lvl = entity.abilities and entity.abilities.powerLevel or 1
        if lvl < (cond.minLevel or 1) then return false end
        -- extraCond: "focus_mode"
        if cond.extraCond == "focus_mode" and not entity.isFocused then
            return false
        end
        return true
    end
    return true
end

-- Bắt đầu cooldown cho một skill của entity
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

-- Đếm ngược cooldown mỗi frame
function SkillSystem:updateCooldowns(dt, entity)
    local id = entity.id or tostring(entity)
    if not self._cooldowns[id] then return end
    for skillId, timer in pairs(self._cooldowns[id]) do
        self._cooldowns[id][skillId] = math.max(0, timer - dt)
    end
end

-- Trả về [0..1] để vẽ cooldown indicator (0 = sẵn sàng, 1 = vừa dùng)
function SkillSystem:getCooldownRatio(entity, skillId)
    local id = entity.id or tostring(entity)
    if not self._cooldowns[id] then return 0 end
    local timer = self._cooldowns[id][skillId] or 0
    local skill = self:getSkill(skillId)
    local total = (skill and skill.fire and skill.fire.cooldown)
               or (skill and skill.cooldown) or 1
    return total > 0 and (timer / total) or 0
end

-- Shortcut đọc nested path bằng dot-notation
-- Ví dụ: get("melee.base.swing_animation.duration") → 0.18
function SkillSystem:get(path)
    local parts  = {}
    for p in path:gmatch("[^%.]+") do parts[#parts+1] = p end
    local node = self._data
    for _, p in ipairs(parts) do
        if type(node) ~= "table" then return nil end
        node = node[p]
    end
    return node
end

-- Trả về raw data (dùng khi cần toàn bộ section)
function SkillSystem:getRaw()
    return self._data
end

return SkillSystem
Thay đổi trong PlayerAbilities.lua
Thay thế hàm loadSkillData() hiện tại và biến SkillData bằng:
lua-- XÓA: local SkillData = nil
-- XÓA: local function loadSkillData() ... end

-- THÊM ở đầu file (sau local Easing):
local SkillSystem = require 'src.systems.combat.SkillSystem'
Thay thế trong PlayerAbilities.new:
lua-- XÓA:
SkillData     = SkillData or loadSkillData()
ab._skillData = SkillData

-- THÊM:
local ss      = SkillSystem.getInstance()
ab._skillData = ss:getRaw()   -- Giữ tương thích ngược với code cũ đang dùng _skillData
ab._ss        = ss            -- Reference mới cho các call sạch hơn
Lý do giữ ab._skillData: Toàn bộ code trong PlayerAbilities hiện tại đang dùng self._skillData.xxx — nếu xóa ngay sẽ crash hàng chục chỗ. Giữ lại để tương thích, dần dần migrate sang self._ss:get(...) ở các file mới.
Ảnh hưởng đến file khác: Không có. SkillSystem chỉ được require trong PlayerAbilities. Các file khác không biết đến nó.

PHẦN 2 — VIẾT MỚI: ComboTracker.lua
Vì sao cần?
PlayerAbilities hiện đang có 3 field combo riêng lẻ (_comboHit, _comboWindowTimer, _comboDir) và logic combo trải rải rác qua _doMeleeAttack, _doComboHit, update. Điều này khiến:

Không có visual feedback rõ ràng (không ai biết combo window đang mở)
Logic reset combo nằm ở nhiều chỗ khác nhau, dễ miss
Không có streak tracking để tính score multiplier sau này

File tạo mới
src/systems/combat/ComboTracker.lua
lua-- src/systems/combat/ComboTracker.lua

local class  = require 'libs.middleclass.middleclass'
local Easing = require 'src.utils.math.Easing'

local ComboTracker = class('ComboTracker')

function ComboTracker:initialize(skillData)
    -- skillData: self._skillData từ PlayerAbilities (để đọc comboWindow, maxHits)
    self._skillData = skillData

    -- State combo hiện tại
    self._hit          = 0      -- hit thứ mấy (0 = chưa bắt đầu)
    self._maxHits      = 1      -- lấy từ scaling khi onHit() được gọi
    self._windowTimer  = 0      -- đếm ngược cửa sổ combo
    self._windowDur    = 0      -- tổng duration của window (để tính ratio)
    self._dir          = 1      -- +1 hoặc -1 (đổi chiều swing)

    -- Streak (số combo hoàn thành liên tiếp không bị reset)
    self._streakCount  = 0
    self._streakTimer  = 0      -- reset streak sau N giây không hit
    self._streakTimeout = 3.0

    -- Callbacks
    self._onComboEnd   = nil    -- fn(streakCount, totalHits)
    self._onHitEvent   = nil    -- fn(hitNum, maxHits, isFinisher)
end

-- Gọi mỗi frame từ PlayerAbilities:update(dt)
function ComboTracker:update(dt)
    -- Đếm ngược combo window
    if self._windowTimer > 0 then
        self._windowTimer = self._windowTimer - dt
        if self._windowTimer <= 0 then
            self._windowTimer = 0
            -- Combo window hết mà không click tiếp → combo kết thúc
            if self._hit > 0 then
                self:_endCombo()
            end
        end
    end

    -- Đếm ngược streak timeout
    if self._hit == 0 and self._streakCount > 0 then
        self._streakTimer = self._streakTimer + dt
        if self._streakTimer >= self._streakTimeout then
            self._streakCount = 0
            self._streakTimer = 0
        end
    end
end

-- Gọi khi PlayerAbilities thực hiện hit thành công
-- powerLevel: để đọc maxHits và comboWindow từ scaling
-- Trả về: { hit, maxHits, dir, isFinisher }
function ComboTracker:onHit(powerLevel)
    local scaling = self:_getScaling(powerLevel)
    local combo   = scaling and scaling.combo

    -- Xác định maxHits cho power level này
    self._maxHits   = (combo and combo.maxHits) or 1
    self._windowDur = (combo and combo.comboWindow) or 0.45

    -- Tăng hit counter
    self._hit = self._hit + 1

    -- Đổi chiều swing mỗi hit
    if self._hit > 1 then
        self._dir = -self._dir
    else
        self._dir = 1  -- Reset về +1 ở hit đầu tiên
    end

    local isFinisher = (self._hit >= self._maxHits) and (self._maxHits > 1)

    -- Fire callback
    if self._onHitEvent then
        self._onHitEvent(self._hit, self._maxHits, isFinisher)
    end

    -- Nếu đạt maxHits → kết thúc combo ngay
    if self._hit >= self._maxHits then
        self._streakCount = self._streakCount + 1
        self._streakTimer = 0
        self:_endCombo()
        return { hit = self._hit, maxHits = self._maxHits,
                 dir = self._dir, isFinisher = true }
    end

    -- Chưa đạt maxHits → mở cửa sổ combo
    self._windowTimer = self._windowDur

    return { hit = self._hit, maxHits = self._maxHits,
             dir = self._dir, isFinisher = false }
end

-- true nếu đang trong combo window (có thể click tiếp)
function ComboTracker:canCombo()
    return self._hit > 0 and self._windowTimer > 0
end

-- Trả về progress cho visual indicator
-- { hit, maxHits, windowRatio [0..1], streakCount }
-- windowRatio = 1.0 vừa mở window, 0.0 sắp hết
function ComboTracker:getProgress()
    local ratio = 0
    if self._windowDur > 0 then
        ratio = self._windowTimer / self._windowDur
    end
    return {
        hit         = self._hit,
        maxHits     = self._maxHits,
        windowRatio = ratio,
        streakCount = self._streakCount,
        dir         = self._dir,
    }
end

-- Reset toàn bộ (gọi khi player hurt, die, bomb)
function ComboTracker:reset()
    if self._hit > 0 then
        self:_endCombo()
    end
    self._hit         = 0
    self._windowTimer = 0
    self._dir         = 1
end

-- Đăng ký callback
function ComboTracker:onComboEnd(fn)  self._onComboEnd  = fn end
function ComboTracker:onHitEvent(fn)  self._onHitEvent  = fn end

-- Getter tiện ích
function ComboTracker:getHit()         return self._hit          end
function ComboTracker:getDir()         return self._dir          end
function ComboTracker:getStreak()      return self._streakCount  end
function ComboTracker:getWindowRatio()
    if self._windowDur <= 0 then return 0 end
    return self._windowTimer / self._windowDur
end

-- ── Private ──────────────────────────────────────────────────

function ComboTracker:_endCombo()
    local totalHits = self._hit
    self._hit         = 0
    self._windowTimer = 0
    self._dir         = 1
    if self._onComboEnd then
        self._onComboEnd(self._streakCount, totalHits)
    end
end

function ComboTracker:_getScaling(powerLevel)
    if not self._skillData then return nil end
    local ps = self._skillData.melee
            and self._skillData.melee.power_scaling
    if not ps then return nil end
    return ps[tostring(powerLevel)] or ps["1"]
end

return ComboTracker
Thay đổi trong PlayerAbilities.lua
Thêm require ở đầu file:
lualocal ComboTracker = require 'src.systems.combat.ComboTracker'
Trong PlayerAbilities.new, thay thế 3 field cũ bằng instance mới:
lua-- XÓA 3 dòng này:
ab._comboHit         = 0
ab._comboWindowTimer = 0
ab._comboDir         = 1

-- THÊM:
ab.comboTracker = ComboTracker(ab._skillData)

-- Đăng ký callback để reset combo khi bị hurt
-- (sẽ kết nối với PlayerStates hook ở Phần 4)
ab.comboTracker:onComboEnd(function(streak, hits)
    -- placeholder: sau này thêm score multiplier
    if streak > 1 then
        print(string.format("[Combo] Streak x%d! (%d hits)", streak, hits))
    end
end)
Trong update(dt), thay thế:
lua-- XÓA:
if self._comboWindowTimer > 0 then
    self._comboWindowTimer = self._comboWindowTimer - dt
    if self._comboWindowTimer <= 0 then
        self._comboHit = 0
        self._comboDir = 1
    end
end

-- THÊM:
self.comboTracker:update(dt)
Trong tryAttack(), thay thế:
lua-- XÓA:
local canCombo = scaling.comboEnabled
             and self._comboHit > 0
             and self._comboWindowTimer > 0

-- THÊM:
local canCombo = scaling.comboEnabled and self.comboTracker:canCombo()
Trong _doMeleeAttack(), thay thế phần combo setup cuối hàm:
lua-- XÓA:
if scaling.comboEnabled then
    self._comboHit         = 1
    self._comboWindowTimer = scaling.combo and scaling.combo.comboWindow or 0.45
    self._comboDir         = 1
end

-- THÊM:
if scaling.comboEnabled then
    self.comboTracker:onHit(self.powerLevel)
end
Trong _doComboHit(), thay thế toàn bộ phần đọc self._comboHit:
lua-- XÓA:
local nextHit = self._comboHit + 1
...
self._comboHit = nextHit
...
self._comboHit = 0
self._comboWindowTimer = 0

-- THÊM:
local progress = self.comboTracker:getProgress()
local nextHit  = progress.hit + 1
...
local hitData  = self.comboTracker:onHit(self.powerLevel)
-- hitData.dir thay thế self._comboDir
-- hitData.isFinisher thay thế check nextHit >= combo.maxHits
Trong draw(), thêm visual combo window indicator:
lua-- THÊM vào cuối phần draw (trước love.graphics.setColor(1,1,1)):
local cp = self.comboTracker:getProgress()
if cp.hit > 0 and cp.windowRatio > 0 then
    local player = self.player
    -- Vòng tròn nhỏ nhấp nháy = combo window còn mở
    local alpha  = cp.windowRatio * 0.7 * Easing.pulse(
        1 - cp.windowRatio)  -- pulse khi sắp hết
    love.graphics.setColor(1, 0.85, 0.2, alpha)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", player.x, player.y,
        self._skillData.melee.base.hitbox.range * 0.4)
    love.graphics.setLineWidth(1)

    -- Chấm nhỏ thể hiện hit progress: ● ● ○ (hit 2/3)
    for i = 1, cp.maxHits do
        local filled = i <= cp.hit
        local cx = player.x - (cp.maxHits - 1) * 6 + (i - 1) * 12
        local cy = player.y + 28
        if filled then
            love.graphics.setColor(1, 0.85, 0.2, 0.9)
            love.graphics.circle("fill", cx, cy, 4)
        else
            love.graphics.setColor(0.5, 0.5, 0.5, 0.5)
            love.graphics.circle("line", cx, cy, 4)
        end
    end
end
Trong drawDebug(), thay thế:
lua-- XÓA:
love.graphics.print(string.format("Combo hit: %d  Window: %.2f",
    self._comboHit, self._comboWindowTimer), x, y+32)

-- THÊM:
local cp = self.comboTracker:getProgress()
love.graphics.print(string.format("Combo: %d/%d  Window: %.0f%%  Streak: %d",
    cp.hit, cp.maxHits, cp.windowRatio * 100, cp.streakCount), x, y+32)
Ảnh hưởng đến file khác:
DebugUI.lua đang đọc player.abilities._comboHit và player.abilities._comboWindowTimer trực tiếp trong hàm _buildLines. Cần sửa 1 dòng:
lua-- TRONG DebugUI.lua, hàm _buildLines, tìm dòng:
-- XÓA:
string.format("Combo: hit%d  Window: %.2fs", ...)

-- THÊM:
local cp = player.abilities.comboTracker
        and player.abilities.comboTracker:getProgress()
        or { hit=0, maxHits=1, windowRatio=0, streakCount=0 }
string.format("Combo: %d/%d  Window: %.0f%%",
    cp.hit, cp.maxHits, cp.windowRatio * 100)

PHẦN 3 — VIẾT MỚI: StatusEffects.lua
Vì sao cần?
Game có kế hoạch RPG sau này và cần nền tảng từ bây giờ. Player đang gây damage lên Boss nhưng không có cách nào gắn thêm hiệu ứng phụ. Boss cũng không có cách nào debuff Player ngoài damage trực tiếp.
File tạo mới
src/systems/combat/StatusEffects.lua
lua-- src/systems/combat/StatusEffects.lua
-- Mỗi Actor có 1 instance của class này
-- Gọi: entity.statusEffects:apply("burn", { duration=2, power=5 })

local class = require 'libs.middleclass.middleclass'

local StatusEffects = class('StatusEffects')

-- ── Định nghĩa các effect hợp lệ ────────────────────────────
-- Tầng 1: Implement đầy đủ
-- Tầng 2: Khai báo slot, logic = no-op (mở rộng sau)

local EFFECT_DEFS = {
    -- Tầng 1 ──────────────────────────────────────────────────
    burn = {
        maxStacks    = 3,
        tickInterval = 0.5,    -- giây giữa mỗi lần gây damage
        stackMode    = "add",  -- "add" = cộng dồn, "refresh" = reset timer
        color        = { 1, 0.4, 0.1 },
    },
    slow = {
        maxStacks    = 1,
        stackMode    = "refresh",
        -- power = multiplier tốc độ (0.5 = chậm 50%)
        color        = { 0.3, 0.5, 1 },
    },
    stun = {
        maxStacks    = 1,
        stackMode    = "refresh",
        color        = { 1, 1, 0.2 },
    },
    weaken = {
        maxStacks    = 1,
        stackMode    = "refresh",
        -- power = multiplier damage nhận vào (1.3 = nhận thêm 30%)
        color        = { 0.8, 0.2, 0.8 },
    },
    blind = {
        maxStacks    = 1,
        stackMode    = "refresh",
        color        = { 0.1, 0.1, 0.1 },
    },
    shield = {
        maxStacks    = 1,
        stackMode    = "refresh",
        -- power = số damage absorb được
        color        = { 0.2, 0.8, 1 },
    },

    -- Tầng 2: Slot sẵn, logic no-op ──────────────────────────
    freeze      = { maxStacks=1, stackMode="refresh", color={0.5,0.8,1},   _tier=2 },
    poison      = { maxStacks=3, stackMode="add",     color={0.3,0.9,0.3}, _tier=2 },
    regenerate  = { maxStacks=1, stackMode="refresh", color={0.2,1,0.4},   _tier=2 },
    berserk     = { maxStacks=1, stackMode="refresh", color={1,0.1,0.1},   _tier=2 },
    invulnerable= { maxStacks=1, stackMode="refresh", color={1,1,1},       _tier=2 },
}

function StatusEffects:initialize()
    -- activeEffects: { [effectName] = { duration, timer, power, stacks, tickTimer } }
    self._active   = {}
    self._onApply  = nil   -- fn(name, entity)
    self._onExpire = nil   -- fn(name, entity)
end

-- ── PUBLIC: apply ────────────────────────────────────────────
-- params = { duration=N, power=N, source=entity }
-- Trả về true nếu apply thành công
function StatusEffects:apply(name, params)
    local def = EFFECT_DEFS[name]
    if not def then
        print("[StatusEffects] Unknown effect: " .. tostring(name))
        return false
    end
    -- Tier 2: no-op nhưng không crash
    if def._tier == 2 then return false end

    params = params or {}
    local dur   = params.duration or 2.0
    local power = params.power    or 1.0

    local existing = self._active[name]
    if existing then
        if def.stackMode == "refresh" then
            existing.timer    = dur
            existing.duration = dur
            existing.power    = power
        elseif def.stackMode == "add" then
            if existing.stacks < def.maxStacks then
                existing.stacks = existing.stacks + 1
                existing.power  = existing.power + power
            end
            existing.timer    = dur  -- refresh timer dù stack hay không
            existing.duration = dur
        end
    else
        self._active[name] = {
            duration   = dur,
            timer      = dur,
            power      = power,
            stacks     = 1,
            tickTimer  = 0,
        }
        if self._onApply then self._onApply(name, nil) end
    end
    return true
end

-- ── PUBLIC: update ───────────────────────────────────────────
-- entity: Actor instance (để gọi takeDamage, đọc speed...)
function StatusEffects:update(dt, entity)
    for name, data in pairs(self._active) do
        data.timer = data.timer - dt

        -- Xử lý tick effects
        local def = EFFECT_DEFS[name]
        if def and def.tickInterval then
            data.tickTimer = data.tickTimer + dt
            if data.tickTimer >= def.tickInterval then
                data.tickTimer = data.tickTimer - def.tickInterval
                self:_applyTick(name, data, entity)
            end
        end

        -- Expire
        if data.timer <= 0 then
            if self._onExpire then self._onExpire(name, entity) end
            self._active[name] = nil
        end
    end
end

-- ── PUBLIC: remove / has / get / getAll / clear ──────────────
function StatusEffects:remove(name)
    if self._active[name] then
        if self._onExpire then self._onExpire(name, nil) end
        self._active[name] = nil
    end
end

function StatusEffects:has(name)
    return self._active[name] ~= nil
end

function StatusEffects:get(name)
    return self._active[name]
end

function StatusEffects:getAll()
    return self._active
end

function StatusEffects:clear()
    self._active = {}
end

-- ── PUBLIC: callbacks ────────────────────────────────────────
function StatusEffects:onApply(fn)   self._onApply  = fn end
function StatusEffects:onExpire(fn)  self._onExpire = fn end

-- ── PUBLIC: stat modifiers (gọi từ Actor/DamageCalculator) ───
-- Trả về speed multiplier (1.0 = không thay đổi)
function StatusEffects:getSpeedMult()
    local slow = self._active.slow
    if slow then return slow.power end  -- power = multiplier (e.g. 0.5)
    return 1.0
end

-- Trả về damage received multiplier
function StatusEffects:getDamageReceivedMult()
    local weaken = self._active.weaken
    if weaken then return weaken.power end  -- e.g. 1.3
    return 1.0
end

-- Trả về true nếu entity bị stun (không thể attack)
function StatusEffects:isStunned()
    return self._active.stun ~= nil
end

-- Shield: absorb damage, trả về lượng damage còn lại sau absorb
function StatusEffects:absorbDamage(amount)
    local shield = self._active.shield
    if not shield then return amount end
    if shield.power >= amount then
        shield.power = shield.power - amount
        if shield.power <= 0 then
            self._active.shield = nil
        end
        return 0   -- toàn bộ damage bị hấp thụ
    else
        local remaining = amount - shield.power
        self._active.shield = nil
        return remaining
    end
end

-- ── PUBLIC: draw (icon nhỏ góc entity) ──────────────────────
-- Gọi từ Boss:draw() hoặc Actor:draw() nếu muốn hiện icons
function StatusEffects:draw(x, y)
    local i = 0
    for name, data in pairs(self._active) do
        local def = EFFECT_DEFS[name]
        if def then
            local cx = x + i * 14 - 20
            local cy = y - 20
            -- Background
            love.graphics.setColor(0, 0, 0, 0.5)
            love.graphics.rectangle("fill", cx - 5, cy - 5, 12, 12, 2)
            -- Color indicator
            local c = def.color
            local ratio = data.timer / data.duration
            love.graphics.setColor(c[1], c[2], c[3], 0.8)
            love.graphics.rectangle("fill", cx - 5, cy - 5 + 12 * (1 - ratio),
                12, 12 * ratio, 2)
            -- Stack count
            if data.stacks and data.stacks > 1 then
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.print(tostring(data.stacks), cx - 3, cy - 4)
            end
            i = i + 1
        end
    end
end

-- ── Private ──────────────────────────────────────────────────
function StatusEffects:_applyTick(name, data, entity)
    if name == "burn" and entity and entity.takeDamage then
        entity:takeDamage(data.power, {
            ignoreDefense = false,
            ignoreIFrames = true,   -- burn xuyên qua i-frames
            silent        = true,
            source        = "burn",
        })
    end
end

return StatusEffects
Thay đổi trong Actor.lua
Thêm require ở đầu:
lualocal StatusEffects = require 'src.systems.combat.StatusEffects'
Trong Actor:initialize, thêm sau self.defense = ...:
lua-- THÊM:
self.statusEffects = StatusEffects()
Trong Actor:update(dt), thêm sau -- Đếm ngược i-frames:
lua-- THÊM:
self.statusEffects:update(dt, self)
Thêm 2 hàm tiện ích vào Actor (sau hàm onHealed):
luafunction Actor:applyEffect(name, params)
    return self.statusEffects:apply(name, params)
end

function Actor:hasEffect(name)
    return self.statusEffects:has(name)
end
Ảnh hưởng đến file khác:
DamageCalculator.lua — thêm đọc weaken effect:
lua-- TRONG DamageCalculator.calculate(), sau Bước 2 (Defense reduction):
-- THÊM Bước 2b:
if defender and defender.statusEffects then
    local mult = defender.statusEffects:getDamageReceivedMult()
    damage = damage * mult
end
Boss.lua — takeDamage hiện tại không dùng Actor. Cần thêm shield check:
lua-- TRONG Boss:takeDamage(amount):
-- THÊM trước self.hp = self.hp - amount:
if self.statusEffects then
    amount = self.statusEffects:absorbDamage(amount)
    if amount <= 0 then return end
end
CombatRenderer.lua — có thể gọi boss.statusEffects:draw(boss.x, boss.y) để hiện icons:
lua-- TRONG CombatRenderer:_drawBossBar(boss), sau khi vẽ bar:
-- THÊM (optional):
if boss.statusEffects then
    boss.statusEffects:draw(boss.x, boss.y)
end

PHẦN 4 — FIX: PlayerStates.lua
4.1 Fix _prevState trong transitions
File: PlayerStates.lua, States.attacking.transitions
lua-- XÓA:
if States.attacking._swingTimer >= States.attacking._swingDuration then
    if isFocusHeld() then
        return "focusing"
    elseif isMouseMoving(player) then
        return "moving"
    else
        return "idle"
    end
end

-- THÊM:
if States.attacking._swingTimer >= States.attacking._swingDuration then
    return States.attacking._prevState or "idle"
end
Lý do: Player đang focus → đánh → bị về "idle" thay vì "focusing" vì code check lại isFocusHeld() sau khi swing xong, đôi khi Shift chưa được nhận lại kịp.
Ảnh hưởng: Không có. Logic hoàn toàn nội bộ PlayerStates.
4.2 Đăng ký on() hooks trong Player:initialize
File: Player.lua, cuối hàm initialize, sau dòng self.stateMachine = PlayerStates.new(self):
lua-- THÊM:
-- Hook: reset combo khi bị hurt
self.stateMachine:on("onEnter", "hurt", function(p)
    if p.abilities and p.abilities.comboTracker then
        p.abilities.comboTracker:reset()
    end
    p._pendingHurt   = false
    p._pendingAttack = false
end)

-- Hook: lock input khi dying
self.stateMachine:on("onEnter", "dying", function(p)
    p._pendingAttack = false
    if p.abilities and p.abilities.comboTracker then
        p.abilities.comboTracker:reset()
    end
end)

-- Hook: placeholder SFX (kết nối sau khi có AudioManager)
self.stateMachine:on("onEnter", "attacking", function(p)
    -- AudioManager:playSFX("slash") khi sẵn sàng
end)
Lý do: Hệ thống callback on() đã được viết hoàn chỉnh trong StateMachine nhưng chưa ai đăng ký. Đây là cách đúng để Player react với state changes mà không làm phức tạp logic trong từng State.
Ảnh hưởng: Không có với các file khác. Chỉ thêm vào Player.lua.
4.3 Dùng getAttackProgress() trong swing arc
File: PlayerAbilities.lua, hàm draw(), phần vẽ swing arc
lua-- TÌM đoạn:
love.graphics.setLineWidth(self._swingLineWidth)

-- THAY BẰNG:
local progress = player._stateMachine
             and player._stateMachine:getAttackProgress() or 1
local lineW = self._swingLineWidth * (1 + (1 - progress) * 1.5)
love.graphics.setLineWidth(lineW)
Lý do: Arc dày ở đầu swing (lực mạnh), mỏng dần cuối swing (đà giảm). Đây là cách dùng đúng getAttackProgress() đang bị export nhưng không ai gọi.
Ảnh hưởng: Chỉ visual, không ảnh hưởng logic.

PHẦN 5 — VIẾT MỚI: ScreenShake.lua
Vì sao cần?
Có ít nhất 4 comment -- TODO: camera:shake(...) trong code. Game không có camera nhưng có thể fake screen shake bằng love.graphics.translate trong draw loop.
File implement
src/effects/ScreenShake.lua (file đã có nhưng trống):
lua-- src/effects/ScreenShake.lua
-- Singleton, không cần camera
-- Dùng: ScreenShake:shake(intensity, duration)
-- Trong draw: ScreenShake:apply() ... vẽ game ... ScreenShake:unapply()

local ScreenShake = {
    _offsetX   = 0,
    _offsetY   = 0,
    _intensity = 0,
    _timer     = 0,
    _duration  = 0,
    _trauma    = 0,   -- [0..1], decay theo thời gian
}

-- intensity: pixel offset tối đa
-- duration:  giây
function ScreenShake:shake(intensity, duration)
    -- Dùng trauma model: shake mạnh hơn khi cộng dồn nhiều hits
    self._trauma   = math.min(1.0, self._trauma + (intensity / 10))
    self._duration = duration
    self._timer    = duration
end

function ScreenShake:update(dt)
    if self._timer <= 0 then
        self._offsetX = 0
        self._offsetY = 0
        self._trauma  = 0
        return
    end

    self._timer   = self._timer - dt
    -- Trauma decay
    self._trauma  = math.max(0, self._trauma - dt * 1.5)

    -- Shake = trauma^2 × intensity × random
    local shake   = self._trauma * self._trauma * 8
    self._offsetX = (math.random() * 2 - 1) * shake
    self._offsetY = (math.random() * 2 - 1) * shake
end

function ScreenShake:apply()
    love.graphics.push()
    love.graphics.translate(self._offsetX, self._offsetY)
end

function ScreenShake:unapply()
    love.graphics.pop()
end

function ScreenShake:isActive()
    return self._timer > 0
end

return ScreenShake
Thay đổi trong BattleScreen.lua
Thêm require:
lualocal ScreenShake = require 'src.effects.ScreenShake'
Trong BattleScreen:update(dt), thêm sau self.cm:update(dt):
luaScreenShake:update(dt)
Trong BattleScreen:draw(), bọc renderer:
lua-- XÓA:
self.renderer:draw(self.cm)

-- THÊM:
ScreenShake:apply()
self.renderer:draw(self.cm)
ScreenShake:unapply()
Trong callback onPlayerHit:
lua-- XÓA:
self.cm:onPlayerHit(function(damage)
    -- TODO: self.camera:shake(2, 0.1)
end)

-- THÊM:
self.cm:onPlayerHit(function(damage)
    ScreenShake:shake(2, 0.12)
end)
Trong Player:initialize, trong hook "hurt":
lua-- THÊM vào hook onEnter hurt (đã tạo ở Phần 4.2):
self.stateMachine:on("onEnter", "hurt", function(p)
    local ScreenShake = require 'src.effects.ScreenShake'
    ScreenShake:shake(3, 0.15)
    ...
end)
Trong PlayerAbilities._doComboHit, thay thế TODO:
lua-- XÓA:
if hitCfg.screenShake and player.camera then
    player.camera:shake(...)
end

-- THÊM:
if hitCfg.screenShake then
    local ScreenShake = require 'src.effects.ScreenShake'
    ScreenShake:shake(
        hitCfg.screenShake.intensity or 3,
        hitCfg.screenShake.duration  or 0.15
    )
end
Ảnh hưởng: ScreenShake là singleton đơn giản, không phụ thuộc vào entity nào. Require ở nhiều chỗ không gây vấn đề vì Lua cache module sau lần require đầu tiên.

PHẦN 6 — FIX NHỎ: BattleScreen.lua
Relay chain keyreleased đang bị đứt. Hiện tại:
lua-- BattleScreen:keyreleased đang gọi thẳng player:keyreleased
-- BYPASS qua CombatManager → không đúng pattern

-- XÓA:
function BattleScreen:keyreleased(key)
    if self.player and self.player.keyreleased then
        self.player:keyreleased(key)
    end
end

-- THÊM:
function BattleScreen:keyreleased(key)
    self.cm:keyreleased(key)  -- relay đúng pattern như keypressed
end
CombatManager:keyreleased đã tồn tại và đã relay xuống player:keyreleased đúng cách. Chỉ cần BattleScreen gọi đúng điểm vào.

TỔNG KẾT — Ma trận thay đổi
FileLoạiNội dung thay đổiCó thể gây lỗi?SkillSystem.luaTạo mớiSingleton load JSONKhôngComboTracker.luaTạo mớiTách combo logicKhôngStatusEffects.luaTạo mớiEffect systemKhôngScreenShake.luaImplementSingleton shakeKhôngPlayerAbilities.luaSửaDùng ComboTracker, SkillSystemCần test — thay field nội bộPlayer.luaThêmĐăng ký hooksKhôngPlayerStates.luaSửa nhỏFix _prevStateKhôngActor.luaThêmStatusEffects instanceCần test — thêm field mớiDamageCalculator.luaThêmĐọc weaken effectKhông — guard nilBoss.luaThêmShield absorb checkKhông — guard nilBattleScreen.luaSửa nhỏScreenShake + relay fixKhôngDebugUI.luaSửa 1 dòngDùng comboTracker APIKhôngCombatRenderer.luaThêm optionalDraw status iconsKhông — optional