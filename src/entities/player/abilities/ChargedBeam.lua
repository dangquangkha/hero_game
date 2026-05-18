-- src/entities/player/abilities/ChargedBeam.lua
-- ============================================================
--  ChargedBeam — Kỹ năng tụ lực bắn laser xuyên thấu của Player
-- ============================================================

local class     = require 'libs.middleclass.middleclass'
local Collision = require 'src.utils.math.Collision'
local Easing    = require 'src.utils.math.Easing'

local ChargedBeam = class('ChargedBeam')

function ChargedBeam:initialize(player, skillData)
    self.player      = player
    self.skillData   = skillData

    self.chargeTimer = 0
    self.isCharging  = false
    self.chargeRatio = 0
    self.beamActive  = false
    self.beamTimer   = 0
    self.beamAngle   = 0
    self.beamLifetime= 0
    self.cooldown    = 0
end

function ChargedBeam:update(dt)
    -- Countdown cooldown
    if self.cooldown > 0 then
        self.cooldown = math.max(0, self.cooldown - dt)
    end

    -- Cập nhật tụ lực
    if self.isCharging then
        local cfg     = self.skillData.ranged.charged_beam.charge
        local maxTime = cfg.maxTime or 1.2
        self.chargeTimer = self.chargeTimer + dt
        self.chargeRatio = math.min(self.chargeTimer / maxTime, 1.0)

        -- Tự động bắn khi đạt full charge
        if self.chargeTimer >= maxTime then
            self.isCharging = false
            self:_fireBeam()
        end
    end

    -- Cập nhật tia laser đang hoạt động
    if self.beamActive then
        self.beamTimer = self.beamTimer + dt
        if self.beamTimer >= self.beamLifetime then
            self.beamActive = false
            self.beamTimer  = 0
        end
    end
end

---Bắt đầu tụ lực
function ChargedBeam:startCharge()
    if self.isCharging then return end
    self.isCharging = true
    self.chargeTimer = 0
    self.chargeRatio = 0
    local mx, my    = love.mouse.getPosition()
    self.beamAngle  = math.atan2(my - self.player.y, mx - self.player.x)
end

---Nhả tụ lực và bắn beam
---@return boolean true nếu bắn thành công
function ChargedBeam:releaseCharge()
    if not self.isCharging then return false end
    self.isCharging = false

    local chargeCfg = self.skillData.ranged.charged_beam.charge
    if self.chargeTimer < (chargeCfg.minTime or 0.4) then
        self.chargeTimer = 0
        self.chargeRatio = 0
        return false -- Hủy do chưa tụ đủ thời gian tối thiểu
    end

    return self:_fireBeam()
end

function ChargedBeam:_fireBeam()
    local player  = self.player
    local cfg     = self.skillData.ranged.charged_beam
    local projCfg = cfg.projectile

    -- Sát thương tỉ lệ thuận theo mức độ charge (partial charge = yếu hơn)
    local fullDmg = projCfg.damage or 80
    local dmg     = fullDmg * (self.chargeRatio ^ 0.7)

    -- Raycast: tìm mọi kẻ địch và Boss nằm trên luồng laser
    local bx, by  = player.x, player.y
    local angle   = self.beamAngle
    local dx      = math.cos(angle)
    local dy      = math.sin(angle)
    local beamLen = projCfg.length or 500

    local cm = player.combatManager
    if cm then
        local allTargets = {}
        if cm.enemies then for _, e in ipairs(cm.enemies) do table.insert(allTargets, e) end end
        if cm.boss and not cm.boss.isDead then table.insert(allTargets, cm.boss) end

        for _, target in ipairs(allTargets) do
            if target.isActive ~= false and not target.isDead then
                local tr = target.hitboxRadius or target.radius or 20
                local hit, _ = Collision.rayCircle(bx, by, dx, dy, beamLen, target.x, target.y, tr)
                if hit then
                    target:takeDamage(dmg, { source = "charged_beam", attacker = player })
                end
            end
        end
    end

    -- Kích hoạt vẽ luồng laser
    self.beamActive   = true
    self.beamTimer    = 0
    self.beamLifetime = cfg.projectile.lifetime or 0.18
    self.cooldown     = cfg.fire.cooldown or 1.2

    -- Giật rung màn hình bằng ScreenShake module mới
    local animCfg = cfg.animation
    if animCfg and animCfg.screenShake then
        local ScreenShake = require 'src.effects.ScreenShake'
        ScreenShake:shake(
            animCfg.screenShake.intensity or 5,
            animCfg.screenShake.duration or 0.2
        )
    end

    self.chargeTimer = 0
    self.chargeRatio = 0
    return true
end

function ChargedBeam:draw()
    local player = self.player

    -- Vẽ laser luồng sáng
    if self.beamActive then
        local t       = Easing.progress(self.beamTimer, self.beamLifetime)
        local alpha   = Easing.map(t, 1.0, 0, Easing.quadOut)
        local cfg     = self.skillData.ranged.charged_beam.projectile
        local beamLen = cfg.length or 500
        local beamW   = cfg.width or 12
        local cc      = cfg.coreColor or { 1, 1, 1 }
        local bc      = cfg.color or { 1.0, 0.9, 0.3 }

        love.graphics.push()
        love.graphics.translate(player.x, player.y)
        love.graphics.rotate(self.beamAngle)

        -- 1. Lớp hào quang (Glow Layer)
        love.graphics.setColor(bc[1], bc[2], bc[3], alpha * 0.25)
        love.graphics.rectangle("fill", 0, -(beamW + cfg.glowRadius) * 0.5, beamLen, beamW + cfg.glowRadius)

        -- 2. Luồng laser chính (Core Beam)
        love.graphics.setColor(bc[1], bc[2], bc[3], alpha)
        love.graphics.rectangle("fill", 0, -beamW * 0.5, beamLen, beamW)

        -- 3. Vết sáng trắng trung tâm (White Center)
        love.graphics.setColor(cc[1], cc[2], cc[3], alpha * 0.9)
        love.graphics.rectangle("fill", 0, -beamW * 0.2, beamLen, beamW * 0.4)

        love.graphics.pop()
    end

    -- Vẽ hiệu ứng tụ lực xoay tròn quanh Player
    if self.isCharging and self.chargeRatio > 0 then
        local ratio  = self.chargeRatio
        local pulse  = 0.5 + 0.5 * math.sin(love.timer.getTime() * 12)
        local radius = 8 + ratio * 24 + pulse * 4 * ratio
        local c      = { 1.0, 0.85, 0.2 }

        love.graphics.setColor(c[1], c[2], c[3], ratio * 0.4)
        love.graphics.circle("fill", player.x, player.y, radius * 1.4)
        love.graphics.setColor(c[1], c[2], c[3], ratio * 0.85)
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", player.x, player.y, radius)
        love.graphics.setLineWidth(1)
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function ChargedBeam:reset()
    self.isCharging  = false
    self.chargeTimer = 0
    self.chargeRatio = 0
    self.beamActive  = false
    self.cooldown    = 0
end

return ChargedBeam
