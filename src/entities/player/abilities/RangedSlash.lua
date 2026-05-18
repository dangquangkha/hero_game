-- src/entities/player/abilities/RangedSlash.lua
-- ============================================================
--  RangedSlash — Kỹ năng bắn sóng kiếm tầm xa của Player
-- ============================================================

local class     = require 'libs.middleclass.middleclass'
local Collision = require 'src.utils.math.Collision'
local Easing    = require 'src.utils.math.Easing'

local RangedSlash = class('RangedSlash')

local function newProjectile(x, y, angle, cfg)
    local speed = cfg.speed or 520
    return {
        x          = x,
        y          = y,
        vx         = math.cos(angle) * speed,
        vy         = math.sin(angle) * speed,
        width      = cfg.width or 48,
        height     = cfg.height or 14,
        angle      = angle,
        damage     = cfg.damage or 22,
        pierce     = cfg.pierce or false,
        lifetime   = cfg.lifetime or 0.55,
        _age       = 0,
        color      = cfg.color or { 0.4, 0.9, 1.0 },
        glowRadius = cfg.glowRadius or 8,
        isAlive    = true,
        _hitList   = {}, -- entities đã hit (tránh va chạm trùng lặp)
    }
end

function RangedSlash:initialize(player, skillData)
    self.player      = player
    self.skillData   = skillData
    self.projectiles = {}
    self.cooldown    = 0
end

function RangedSlash:update(dt)
    -- Countdown cooldown
    if self.cooldown > 0 then
        self.cooldown = math.max(0, self.cooldown - dt)
    end

    -- Cập nhật di chuyển và va chạm đạn sóng kiếm
    local player = self.player
    local cm     = player.combatManager
    local W      = love.graphics.getWidth()
    local H      = love.graphics.getHeight()

    for i = #self.projectiles, 1, -1 do
        local p = self.projectiles[i]
        if not p.isAlive then
            table.remove(self.projectiles, i)
        else
            p.x    = p.x + p.vx * dt
            p.y    = p.y + p.vy * dt
            p._age = p._age + dt

            -- Tự hủy khi hết thời gian sống hoặc bay ra ngoài màn hình
            if p._age >= p.lifetime
            or p.x < -50 or p.x > W + 50
            or p.y < -50 or p.y > H + 50 then
                p.isAlive = false
            else
                -- Tính toán va chạm với kẻ địch và Boss
                if cm then
                    local allTargets = {}
                    if cm.enemies then
                        for _, e in ipairs(cm.enemies) do table.insert(allTargets, e) end
                    end
                    if cm.boss and not cm.boss.isDead then
                        table.insert(allTargets, cm.boss)
                    end

                    for _, target in ipairs(allTargets) do
                        if target.isActive ~= false and not target.isDead then
                            if not p._hitList[target] then
                                local tr = target.hitboxRadius or target.radius or 20
                                if Collision.circleAabb(
                                    target.x, target.y, tr,
                                    p.x - p.width * 0.5,
                                    p.y - p.height * 0.5,
                                    p.width, p.height)
                                then
                                    target:takeDamage(p.damage, { source = "ranged", attacker = player })
                                    p._hitList[target] = true
                                    if not p.pierce then
                                        p.isAlive = false
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

---Bắn một đạn sóng kiếm
---@param angle number Hướng bắn (player -> mouse)
---@return boolean true nếu bắn thành công
function RangedSlash:tryAttack(angle)
    if self.cooldown > 0 then return false end

    local cfg     = self.skillData.ranged.slash_wave
    local projCfg = cfg.projectile

    local p = newProjectile(self.player.x, self.player.y, angle, projCfg)
    table.insert(self.projectiles, p)

    self.cooldown = cfg.fire.cooldown or 0.55

    -- Kích hoạt swing animation nhẹ tương ứng khi bắn đạn tầm xa
    self.player.abilities.melee:_startSwingAnim(angle, {
        duration   = 0.12,
        startAngle = -0.4,
        endAngle   = 0.4,
        easing     = "linear",
        arcColor   = projCfg.color or { 0.4, 0.9, 1.0 },
        arcAlpha   = 0.35,
        lineWidth  = 1.5,
    })

    return true
end

function RangedSlash:draw()
    for _, p in ipairs(self.projectiles) do
        if p.isAlive then
            local ageRatio = p._age / p.lifetime
            local alpha    = Easing.map(ageRatio, 1.0, 0.3, Easing.sineOut)
            local c        = p.color

            love.graphics.push()
            love.graphics.translate(p.x, p.y)
            love.graphics.rotate(p.angle)

            -- Hiệu ứng phát sáng (Glow)
            love.graphics.setColor(c[1], c[2], c[3], alpha * 0.3)
            love.graphics.ellipse("fill", 0, 0,
                p.width * 0.5 + p.glowRadius,
                p.height * 0.5 + p.glowRadius * 0.4)

            -- Core đạn chính (Core)
            love.graphics.setColor(c[1], c[2], c[3], alpha)
            love.graphics.ellipse("fill", 0, 0, p.width * 0.5, p.height * 0.5)

            -- Điểm sáng nhỏ phía trước (Highlight)
            love.graphics.setColor(1, 1, 1, alpha * 0.5)
            love.graphics.ellipse("fill", -p.width * 0.1, -p.height * 0.1,
                p.width * 0.25, p.height * 0.25)

            love.graphics.pop()
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function RangedSlash:reset()
    self.projectiles = {}
    self.cooldown    = 0
end

return RangedSlash
