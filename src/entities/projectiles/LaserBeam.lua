-- =============================================================================
-- LASER BEAM CLASS (LỚP TIA LASER TỬ THẦN)
-- =============================================================================
-- Mô tả  : Kế thừa từ BaseLaser.
-- =============================================================================

local class      = require 'libs.middleclass.middleclass'
local BaseLaser = require 'src.entities.base.BaseLaser'

local LaserBeam = class('LaserBeam', BaseLaser)

function LaserBeam:initialize(source, offsetX, offsetY, angle, properties)
    properties = properties or {}
    properties.source = source
    properties.offsetX = offsetX or 0
    properties.offsetY = offsetY or 0
    
    BaseLaser.initialize(self, 0, 0, angle, properties)
end

return LaserBeam
