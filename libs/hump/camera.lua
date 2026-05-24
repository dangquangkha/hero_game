-- libs/hump/camera.lua
-- Simplified hump-compatible camera implementation
-- Compatible with hump.camera API (attach/detach/worldCoords/toWorld)

local Camera = {}
Camera.__index = Camera

setmetatable(Camera, {
    __call = function(_, x, y, zoom, rot)
        return Camera.new(x, y, zoom, rot)
    end
})

function Camera.new(x, y, zoom, rot)
    return setmetatable({
        x    = x    or 0,
        y    = y    or 0,
        zoom = zoom or 1,
        rot  = rot  or 0,
    }, Camera)
end

function Camera:attach()
    love.graphics.push()
    local W = love.graphics.getWidth()
    local H = love.graphics.getHeight()
    love.graphics.translate(W * 0.5, H * 0.5)
    love.graphics.rotate(-self.rot)
    love.graphics.scale(self.zoom, self.zoom)
    love.graphics.translate(-self.x, -self.y)
end

function Camera:detach()
    love.graphics.pop()
end

-- Chuyển tọa độ màn hình → tọa độ thế giới
function Camera:worldCoords(sx, sy)
    local W = love.graphics.getWidth()
    local H = love.graphics.getHeight()
    local dx = (sx - W * 0.5) / self.zoom
    local dy = (sy - H * 0.5) / self.zoom
    -- Xoay ngược nếu có rotation
    local cos_r = math.cos(self.rot)
    local sin_r = math.sin(self.rot)
    local wx = self.x + cos_r * dx - sin_r * dy
    local wy = self.y + sin_r * dx + cos_r * dy
    return wx, wy
end

-- Alias (một số code dùng toWorld thay worldCoords)
Camera.toWorld = Camera.worldCoords

-- Chuyển tọa độ thế giới → tọa độ màn hình
function Camera:screenCoords(wx, wy)
    local W = love.graphics.getWidth()
    local H = love.graphics.getHeight()
    local dx = wx - self.x
    local dy = wy - self.y
    local cos_r = math.cos(-self.rot)
    local sin_r = math.sin(-self.rot)
    local sx = cos_r * dx - sin_r * dy
    local sy = sin_r * dx + cos_r * dy
    return sx * self.zoom + W * 0.5, sy * self.zoom + H * 0.5
end

Camera.toScreen = Camera.screenCoords

function Camera:move(dx, dy)
    self.x = self.x + dx
    self.y = self.y + dy
end

function Camera:lookAt(x, y)
    self.x = x
    self.y = y
end

function Camera:rotate(dr)
    self.rot = self.rot + dr
end

function Camera:setZoom(z)
    self.zoom = z
end

function Camera:draw(...)
    local args = {...}
    self:attach()
    for _, fn in ipairs(args) do
        fn()
    end
    self:detach()
end

return Camera
