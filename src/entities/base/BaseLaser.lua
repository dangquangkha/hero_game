local class      = require 'libs.middleclass.middleclass'
local Projectile = require 'src.entities.base.Projectile'

local BaseLaser = class('BaseLaser', Projectile)

function BaseLaser:initialize(x, y, angle, properties)
    Projectile.initialize(self, x, y, angle, 0)
    
    properties = properties or {}
    
    self.isLaser = true
    
    self.length = properties.length or 1500
    self.width  = properties.width  or 20
    self.damage = properties.damage or 1
    self.color  = properties.color  or {1, 0, 0}
    
    self.telegraphDuration = properties.telegraph or 1.0
    self.activeDuration    = properties.duration  or 2.0
    
    self.state = self.telegraphDuration > 0 and "telegraphing" or "firing"
    self.sweepSpeed = properties.sweepSpeed or 0
    
    -- Cho phép bám theo mục tiêu nếu được thiết lập (như LaserBeam)
    self.source = properties.source or nil
    self.offsetX = properties.offsetX or 0
    self.offsetY = properties.offsetY or 0
end

function BaseLaser:update(dt)
    -- 1. Bám theo nguồn phát (nếu có)
    if self.source and not self.source.isDead then
        self.x = self.source.x + self.offsetX
        self.y = self.source.y + self.offsetY
    end

    -- 2. Xử lý quét góc
    if self.sweepSpeed ~= 0 and self.state == "firing" then
        self.angle = self.angle + self.sweepSpeed * dt
    end

    -- 3. Máy trạng thái
    if self.state == "telegraphing" then
        self.telegraphDuration = self.telegraphDuration - dt
        if self.telegraphDuration <= 0 then
            self.state = "firing"
        end
    elseif self.state == "firing" then
        self.activeDuration = self.activeDuration - dt
        if self.activeDuration <= 0 then
            self.isDead = true
        end
    end
end

function BaseLaser:draw()
    love.graphics.push()
    love.graphics.translate(self.x, self.y)
    love.graphics.rotate(self.angle)

    if self.state == "telegraphing" then
        self:drawTelegraph()
    elseif self.state == "firing" then
        self:drawFiring()
    end

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

-- Có thể ghi đè (override) ở lớp con nếu muốn đổi cách vẽ
function BaseLaser:drawTelegraph()
    local blink = (math.sin(love.timer.getTime() * 30) + 1) / 2
    love.graphics.setColor(self.color[1], self.color[2], self.color[3], 0.3 + blink * 0.2)
    love.graphics.rectangle("fill", 0, -1, self.length, 2)
end

function BaseLaser:drawFiring()
    love.graphics.setColor(self.color[1], self.color[2], self.color[3], 0.5)
    love.graphics.rectangle("fill", 0, -self.width / 2, self.length, self.width)

    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle("fill", 0, -self.width / 4, self.length, self.width / 2)
end

function BaseLaser:isLethal()
    return self.state == "firing"
end

return BaseLaser
