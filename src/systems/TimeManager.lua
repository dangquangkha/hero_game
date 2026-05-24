-- src/systems/TimeManager.lua
local class = require 'libs.middleclass.middleclass'

local TimeManager = class('TimeManager')

function TimeManager:initialize()
    self.timeScale = 1.0
    self.hitStopTimer = 0
    self.targetTimeScale = 1.0
    self.slowMoTimer = 0
end

--- Áp dụng Hit Stop (dừng hoàn toàn thời gian trong số giây chỉ định)
---@param duration number Thời gian dừng (giây, thường rất nhỏ như 0.05 - 0.1s)
function TimeManager:hitStop(duration)
    self.hitStopTimer = duration
end

--- Áp dụng Slow Motion
---@param scale number Tỉ lệ thời gian (0.0 đến 1.0)
---@param duration number Thời gian kéo dài slow motion
function TimeManager:slowMo(scale, duration)
    self.targetTimeScale = math.max(0, math.min(1, scale))
    self.slowMoTimer = duration
end

--- Trả về dt đã được scale (tỉ lệ)
---@param dt number Unscaled dt (thời gian thực)
---@return number scaled_dt, number unscaled_dt
function TimeManager:update(dt)
    -- Nếu đang Hit Stop, thời gian bị ngưng đọng hoàn toàn
    if self.hitStopTimer > 0 then
        self.hitStopTimer = self.hitStopTimer - dt
        return 0, dt -- Scaled dt = 0
    end

    -- Nếu đang Slow Mo, áp dụng scale
    if self.slowMoTimer > 0 then
        self.slowMoTimer = self.slowMoTimer - dt
        self.timeScale = self.targetTimeScale
        if self.slowMoTimer <= 0 then
            self.timeScale = 1.0
        end
    else
        self.timeScale = 1.0
    end

    -- Đảm bảo không bị âm
    local scaledDt = dt * self.timeScale
    return math.max(0, scaledDt), dt
end

return TimeManager
