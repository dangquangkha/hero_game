-- src/effects/HitStop.lua
local HitStop = {
    timer = 0
}

function HitStop:stop(duration)
    -- Lấy thời gian dừng lớn nhất (nếu nhiều hit xảy ra cùng lúc)
    self.timer = math.max(self.timer, duration)
end

function HitStop:update(dt)
    if self.timer > 0 then
        self.timer = self.timer - dt
        -- Trả về true nghĩa là đang Hit Stop (nên bỏ qua update game)
        return true
    end
    return false
end

return HitStop
