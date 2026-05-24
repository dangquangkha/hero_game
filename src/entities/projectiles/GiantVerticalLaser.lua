-- =============================================================================
-- GIANT VERTICAL LASER CLASS
-- =============================================================================
-- Mô tả  : Kế thừa từ BaseLaser. Tia laser khổng lồ che phủ nửa màn hình.
-- =============================================================================

local class      = require 'libs.middleclass.middleclass'
local BaseLaser = require 'src.entities.base.BaseLaser'

local GiantVerticalLaser = class('GiantVerticalLaser', BaseLaser)

function GiantVerticalLaser:initialize(x, y, angle, properties)
    properties = properties or {}
    
    properties.length = properties.length or 2000
    properties.width  = properties.width  or (love.graphics.getWidth() and (love.graphics.getWidth() - 200) or 600)
    properties.color  = properties.color  or {1, 0.2, 0.5} -- Màu hồng/đỏ mặc định
    properties.telegraph = properties.telegraph or 1.5
    properties.duration  = properties.duration  or 1.0
    
    BaseLaser.initialize(self, x, y, angle, properties)
end

-- Override hàm vẽ để giữ nguyên visual effect nhấp nháy đặc biệt
function GiantVerticalLaser:drawTelegraph()
    local blink = (math.sin(love.timer.getTime() * 40) + 1) / 2
    love.graphics.setColor(self.color[1], self.color[2], self.color[3], 0.2 + blink * 0.3)
    -- Vẽ vùng nhấp nháy choán hết vùng bắn để cảnh báo
    love.graphics.rectangle("fill", 0, -self.width / 2, self.length, self.width)
end

function GiantVerticalLaser:drawFiring()
    love.graphics.setColor(self.color[1], self.color[2], self.color[3], 0.75)
    love.graphics.rectangle("fill", 0, -self.width / 2, self.length, self.width)

    love.graphics.setColor(1, 1, 1, 0.9)
    love.graphics.rectangle("fill", 0, -self.width / 4, self.length, self.width / 2)
end

return GiantVerticalLaser
