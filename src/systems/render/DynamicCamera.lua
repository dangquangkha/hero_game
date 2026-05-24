-- src/systems/render/DynamicCamera.lua
local class = require 'libs.middleclass.middleclass'
local Camera = require 'libs.hump.camera'
local Vector2 = require 'src.utils.math.Vector2'

local DynamicCamera = class('DynamicCamera')

function DynamicCamera:initialize(x, y)
    self.cam = Camera(x, y)
    
    self.targetX = x or 0
    self.targetY = y or 0
    
    self.lerpFactor = 5.0
    self.lookaheadFactor = 0.2 -- Độ dời về phía con trỏ chuột
    self.baseZoom = 1.0
end

function DynamicCamera:update(dt, playerX, playerY)
    -- Lấy vị trí chuột thực (màn hình)
    local mx, my = love.mouse.getPosition()
    
    -- Chuyển tọa độ chuột thành tọa độ thế giới thông qua camera hiện tại
    local worldMx, worldMy = self.cam:worldCoords(mx, my)
    
    -- Tính toán điểm ngắm Lookahead (chỉ dời một ít về phía chuột)
    local dx = worldMx - playerX
    local dy = worldMy - playerY
    
    self.targetX = playerX + dx * self.lookaheadFactor
    self.targetY = playerY + dy * self.lookaheadFactor
    
    -- Lerp mượt mà vị trí camera về target
    self.cam.x = self.cam.x + (self.targetX - self.cam.x) * self.lerpFactor * dt
    self.cam.y = self.cam.y + (self.targetY - self.cam.y) * self.lerpFactor * dt
end

function DynamicCamera:attach()
    self.cam:attach()
end

function DynamicCamera:detach()
    self.cam:detach()
end

function DynamicCamera:worldCoords(x, y)
    return self.cam:worldCoords(x, y)
end

return DynamicCamera
