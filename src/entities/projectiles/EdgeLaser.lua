-- =============================================================================
-- EDGE LASER CLASS
-- =============================================================================
-- Mô tả  : Kế thừa từ BaseLaser. Mỏng hơn xíu để dễ né.
-- =============================================================================

local class      = require 'libs.middleclass.middleclass'
local BaseLaser = require 'src.entities.base.BaseLaser'

local EdgeLaser = class('EdgeLaser', BaseLaser)

function EdgeLaser:initialize(x, y, angle, properties)
    properties = properties or {}
    
    -- Thiết lập thuộc tính riêng nếu có (hoặc để properties từ bên ngoài quyết định)
    properties.width  = properties.width  or 15  -- Mỏng hơn xíu để dễ né
    properties.color  = properties.color  or {1, 0.2, 0.5} -- Màu hồng/đỏ
    
    BaseLaser.initialize(self, x, y, angle, properties)
end

return EdgeLaser
