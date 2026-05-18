-- src/entities/player/abilities/BombAbility.lua
-- ============================================================
--  BombAbility — Kỹ năng bom tối thượng của Player
-- ============================================================

local class  = require 'libs.middleclass.middleclass'
local Easing = require 'src.utils.math.Easing'

local BombAbility = class('BombAbility')

function BombAbility:initialize(player, skillData)
    self.player    = player
    self.skillData = skillData

    local bombCfg            = skillData.bomb.base
    self.active              = false
    self.timer               = 0
    self.duration            = bombCfg.duration or 2.0
    self.damageRate          = bombCfg.damagePerSec or 200
    self.waveTimer           = 0
    self.waveInterval        = bombCfg.visual.waveInterval or 0.15
    self.iframes             = bombCfg.iframes or 2.2
    self.bombStock           = bombCfg.maxStock or 3
end

function BombAbility:update(dt)
    if not self.active then return end

    local player = self.player
    self.timer     = self.timer + dt
    self.waveTimer = self.waveTimer + dt

    -- Áp sát thương lên toàn bộ enemy và Boss trên màn hình
    local cm = player.combatManager
    if cm then
        if cm.enemies then
            for _, e in ipairs(cm.enemies) do
                if not e.isDead then
                    e:takeDamage(self.damageRate * dt,
                        { ignoreDefense = true, ignoreIFrames = true, silent = true })
                end
            end
        end
        if cm.boss and not cm.boss.isDead then
            cm.boss:takeDamage(self.damageRate * dt,
                { ignoreDefense = true, ignoreIFrames = true, silent = true })
        end
    end

    -- Đăng ký sinh shockwaves định kỳ
    if self.waveTimer >= self.waveInterval then
        self.waveTimer = self.waveTimer - self.waveInterval
        -- TODO: spawn shockwave rings particle hiệu ứng khi cần
    end

    -- Kết thúc bom
    if self.timer >= self.duration then
        self.active = false
        self.timer  = 0
        print("[PlayerAbilities] BOMB ended")
    end
end

---Kích hoạt bom tối thượng dọn sạch màn hình
function BombAbility:activate()
    if self.active then return end
    if self.bombStock <= 0 then return end

    self.bombStock  = self.bombStock - 1
    self.active     = true
    self.timer      = 0
    self.waveTimer  = 0

    -- Dọn sạch đạn của boss trên màn hình
    local bm = self.player.combatManager and self.player.combatManager.bulletManager
    if bm and bm.projectiles then
        for _, b in ipairs(bm.projectiles) do b.isAlive = false end
    end

    -- Cho Player thời gian bất tử
    self.player:startInvincibility(self.iframes)

    print("[PlayerAbilities] BOMB activated — screen cleared!")
end

function BombAbility:draw()
    if not self.active then return end

    local player = self.player
    local W      = love.graphics.getWidth()
    local H      = love.graphics.getHeight()
    local t      = Easing.progress(self.timer, self.duration)
    local vis    = self.skillData.bomb.base.visual
    local alpha  = Easing.pulse(t) * (vis.flashAlphaMax or 0.35)

    -- Vẽ lóe sáng toàn màn hình
    love.graphics.setColor(1, 1, 1, alpha)
    love.graphics.rectangle("fill", 0, 0, W, H)

    -- Vẽ vòng tròn chấn động lan tỏa rộng dần
    local rc = vis.ringColor or { 0.6, 0.9, 1.0 }
    local r  = t * math.sqrt(W * W + H * H)
    love.graphics.setColor(rc[1], rc[2], rc[3], alpha * 1.5)
    love.graphics.setLineWidth(vis.ringLineWidth or 3)
    love.graphics.circle("line", player.x, player.y, r)
    love.graphics.setLineWidth(1)

    love.graphics.setColor(1, 1, 1, 1)
end

function BombAbility:reset()
    self.active = false
    self.timer  = 0
end

return BombAbility
