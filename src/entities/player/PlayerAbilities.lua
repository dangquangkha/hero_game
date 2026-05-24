-- src/entities/player/PlayerAbilities.lua
-- ============================================================
--  PlayerAbilities — Hệ thống kỹ năng Player (Mouse-driven)
--
--  TÁI CẤU TRÚC HƯỚNG ĐỐI TƯỢNG (OOP):
--    - Chuyển đổi từ God Class cồng kềnh (1000+ dòng) thành
--      một Coordinator Hub cực kỳ sạch sẽ và dễ bảo trì.
--    - Ủy quyền toàn bộ logic chuyên môn cho các Component con
--      nằm trong folder src/entities/player/abilities/ và
--      visual effect src/effects/.
--    - Đảm bảo tương thích ngược 100% với Player.lua,
--      PlayerStates.lua, và DebugUI.lua.
-- ============================================================

local SkillSystem   = require 'src.systems.combat.SkillSystem'
local TrailRenderer = require 'src.effects.TrailRenderer'
local MeleeSlash    = require 'src.entities.player.abilities.MeleeSlash'
local RangedSlash   = require 'src.entities.player.abilities.RangedSlash'
local ChargedBeam   = require 'src.entities.player.abilities.ChargedBeam'
local BombAbility   = require 'src.entities.player.abilities.BombAbility'

local MAX_POWER = 4

local PlayerAbilities = {}
PlayerAbilities.__index = PlayerAbilities

function PlayerAbilities.new(player)
    local ab = setmetatable({}, PlayerAbilities)

    ab.player     = player
    local ss      = SkillSystem.getInstance()
    ab._skillData = ss:getRaw()
    ab._ss        = ss

    -- Cấp độ sức mạnh
    ab.powerLevel = 4

    -- Khởi tạo 5 sub-classes độc lập theo OOP
    ab.trail  = TrailRenderer(ab._skillData.trail.base)
    ab.melee  = MeleeSlash(player, ab._skillData)
    ab.ranged = RangedSlash(player, ab._skillData)
    ab.beam   = ChargedBeam(player, ab._skillData)
    ab.bomb   = BombAbility(player, ab._skillData)

    -- Đảm bảo tương thích ngược cho Player.lua / DebugUI.lua
    ab.comboTracker = ab.melee.comboTracker
    ab.comboTracker:onComboEnd(function(streak, hits)
        if streak > 1 then
            print(string.format("[Combo] Streak x%d! (%d hits)", streak, hits))
        end
    end)

    -- Các thuộc tính tương thích ngược ban đầu
    ab._meleeCooldown         = 0
    ab._rangedCooldown        = 0
    ab.projectiles            = ab.ranged.projectiles
    ab.bombStock              = ab.bomb.bombStock
    ab._currentSwingDuration  = 0
    ab._isCharging            = false
    ab._chargeRatio           = 0
    ab._beamActive            = false
    ab._bombActive            = false
    ab._trail                 = ab.trail._samples

    -- Special ability slot
    ab.specialAbility         = nil

    return ab
end

-- ────────────────────────────────────────────────────────────
--  UPDATE LOOP
-- ────────────────────────────────────────────────────────────

function PlayerAbilities:update(dt)
    local player = self.player

    -- Xử lý đóng băng đòn đánh khi có hitstop cận chiến
    if self.melee.hitStopTimer > 0 then
        self.melee:update(dt)
        return
    end

    -- Cập nhật 5 component con độc lập
    local speed = player.velocity and player.velocity:length() or 0
    self.trail:update(dt, player.x, player.y, player.width, player.height, speed)
    self.melee:update(dt)
    self.ranged:update(dt)
    self.beam:update(dt)
    self.bomb:update(dt)

    -- Đồng bộ hóa các trường thuộc tính để tương thích ngược
    self._meleeCooldown        = self.melee.cooldown
    self._rangedCooldown       = self.ranged.cooldown
    self.projectiles           = self.ranged.projectiles
    self.bombStock             = self.bomb.bombStock
    self._currentSwingDuration = self.melee.currentSwingDuration
    self._isCharging           = self.beam.isCharging
    self._chargeRatio          = self.beam.chargeRatio
    self._beamActive           = self.beam.beamActive
    self._bombActive           = self.bomb.active

    -- Cập nhật Special Ability phụ trợ
    if self.specialAbility and self.specialAbility.update then
        self.specialAbility:update(player, dt)
    end
end

-- ────────────────────────────────────────────────────────────
--  ATTACK TRIGGER & CONDITIONS
-- ────────────────────────────────────────────────────────────

function PlayerAbilities:tryAttack()
    local player = self.player
    if player.isDead then return false end

    local scaling = self:_getScaling()
    local mx, my  = love.mouse.getPosition()
    local angle   = math.atan2(my - player.y, mx - player.x)

    -- Nếu đang trong cửa sổ combo -> tiếp tục chuỗi chém thường/combo
    if scaling.comboEnabled and self.comboTracker:canCombo() then
        return self.melee:tryAttack(angle, scaling)
    end

    -- Quyết định giữa cận chiến (Melee) và tầm xa (Ranged)
    local meleeTargets = self.melee:_getMeleeTargets(angle, scaling)
    local hasMeleeTarget = #meleeTargets > 0

    if hasMeleeTarget or not self:_canUseRanged() then
        return self.melee:tryAttack(angle, scaling)
    else
        return self.ranged:tryAttack(angle)
    end
end

function PlayerAbilities:startCharge()
    if not self:_canUseChargedBeam() then return end
    self.beam:startCharge()
end

function PlayerAbilities:releaseCharge()
    return self.beam:releaseCharge()
end

function PlayerAbilities:activateBomb()
    self.bomb:activate()
end

-- ────────────────────────────────────────────────────────────
--  INTERNAL HELPER METHODS
-- ────────────────────────────────────────────────────────────

function PlayerAbilities:_getScaling()
    local lvlKey  = tostring(self.powerLevel)
    local scaling = self._skillData.melee.power_scaling[lvlKey]
    return scaling or self._skillData.melee.power_scaling["1"]
end

function PlayerAbilities:_canUseRanged()
    local cfg = self._skillData.ranged.slash_wave
    return self.powerLevel >= (cfg.condition.minLevel or 3)
end

function PlayerAbilities:_canUseChargedBeam()
    local cfg = self._skillData.ranged.charged_beam
    local focusCond = cfg.condition.extraCond == "focus_mode"
    local levelOK   = self.powerLevel >= (cfg.condition.minLevel or 4)
    local focusOK   = not focusCond or self.player.isFocused
    return levelOK and focusOK
end

-- ────────────────────────────────────────────────────────────
--  POWER SYSTEM
-- ────────────────────────────────────────────────────────────

function PlayerAbilities:gainPower(amount)
    local old = self.powerLevel
    self.powerLevel = math.min(MAX_POWER, self.powerLevel + (amount or 1))
    if self.powerLevel ~= old then
        print(string.format("[PlayerAbilities] Power: %d → %d", old, self.powerLevel))
    end
end

function PlayerAbilities:losePower(amount)
    self.powerLevel = math.max(1, self.powerLevel - (amount or 1))
    self.comboTracker:reset()
end

function PlayerAbilities:getPowerLevel()  return self.powerLevel end
function PlayerAbilities:isMaxPower()     return self.powerLevel >= MAX_POWER end

-- ────────────────────────────────────────────────────────────
--  SPECIAL SLOT
-- ────────────────────────────────────────────────────────────

function PlayerAbilities:setSpecial(ability)
    self.specialAbility = ability
end

function PlayerAbilities:activateSpecial()
    if self.specialAbility and self.specialAbility.activate then
        self.specialAbility:activate(self.player)
    end
end

-- ────────────────────────────────────────────────────────────
--  INPUT RELAY
-- ────────────────────────────────────────────────────────────

function PlayerAbilities:keypressed(key)
    if key == "x" then self:activateBomb() end
    if key == "c" then self:activateSpecial() end
    if self.specialAbility and self.specialAbility.keypressed then
        self.specialAbility:keypressed(self.player, key)
    end
end

function PlayerAbilities:keyreleased(key)
    -- reserved
end

-- ────────────────────────────────────────────────────────────
--  DRAW & DEBUG
-- ────────────────────────────────────────────────────────────

function PlayerAbilities:draw()
    -- 1. Vẽ bóng mờ di chuyển
    self.trail:draw()

    -- 2. Vẽ cận chiến & swing arc
    self.melee:draw()

    -- 3. Vẽ đạn sóng kiếm tầm xa
    self.ranged:draw()

    -- 4. Vẽ laser tụ lực
    self.beam:draw()

    -- 5. Vẽ bom tối thượng
    self.bomb:draw()

    -- 6. Vẽ Special Ability phụ trợ
    if self.specialAbility and self.specialAbility.draw then
        self.specialAbility:draw(self.player)
    end
end

function PlayerAbilities:drawDebug()
    local player = self.player
    local x, y   = 10, love.graphics.getHeight() - 110

    love.graphics.setColor(0, 0, 0, 0.55)
    love.graphics.rectangle("fill", x - 4, y - 4, 260, 100, 4)

    love.graphics.setColor(0.4, 1, 0.8)
    love.graphics.print(string.format("Power:  %d / %d", self.powerLevel, MAX_POWER), x, y)
    love.graphics.print(string.format("Melee CD: %.2f  Ranged CD: %.2f", self._meleeCooldown, self._rangedCooldown), x, y+16)
    local cp = self.comboTracker:getProgress()
    love.graphics.print(string.format("Combo: %d/%d  Window: %.0f%%  Streak: %d",
        cp.hit, cp.maxHits, cp.windowRatio * 100, cp.streakCount), x, y+32)
    love.graphics.print(string.format("Charge: %.0f%%  Beam: %s", self._chargeRatio*100, tostring(self._beamActive)), x, y+48)
    love.graphics.print(string.format("Bomb stock: %d  Active: %s", self.bombStock, tostring(self._bombActive)), x, y+64)
    love.graphics.print(string.format("Projectiles: %d  Trail: %d", #self.projectiles, #self.trail._samples), x, y+80)

    -- Vẽ đòn chém cận chiến debug
    self.melee:drawDebug()
end

return {
    new       = function(player) return PlayerAbilities.new(player) end,
    MAX_POWER = MAX_POWER,
}