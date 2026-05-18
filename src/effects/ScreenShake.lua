-- src/effects/ScreenShake.lua
-- ============================================================
--  ScreenShake — Hệ thống Rung màn hình (Singleton)
--
--  Vai trò:
--    Mô phỏng hiệu ứng camera shake bằng cách di chuyển gốc tọa độ 
--    (translate) của Love2D trong hàm vẽ. Không phụ thuộc vào thực thể.
--    Sử dụng mô hình chấn thương (Trauma model) phi tuyến tính:
--    `shake = trauma^2 * intensity * random` giúp hiệu ứng mượt mà và tự nhiên.
--
--  Cách dùng:
--    local ScreenShake = require 'src/effects/ScreenShake'
--    ScreenShake:shake(3, 0.15)   -- Rung với độ mạnh 3 trong 0.15s
--
--  Trong draw loop của BattleScreen:
--    ScreenShake:apply()
--    -- Vẽ toàn bộ game...
--    ScreenShake:unapply()
-- ============================================================

local ScreenShake = {
    _offsetX   = 0,
    _offsetY   = 0,
    _intensity = 0,
    _timer     = 0,
    _duration  = 0,
    _trauma    = 0,   -- Giá trị chấn thương [0..1], giảm dần theo thời gian
}

-- ────────────────────────────────────────────────────────────
--  PUBLIC API
-- ────────────────────────────────────────────────────────────

-- Bắt đầu rung màn hình
-- intensity: Độ lệch pixel tối đa
-- duration: Thời gian kéo dài (giây)
function ScreenShake:shake(intensity, duration)
    -- Cộng dồn chấn thương để dồn dập hơn khi chịu nhiều sát thương liên tiếp
    self._trauma   = math.min(1.0, self._trauma + (intensity / 10))
    self._duration = duration
    self._timer    = duration
end

-- Cập nhật offset rung mỗi frame
function ScreenShake:update(dt)
    if self._timer <= 0 then
        self._offsetX = 0
        self._offsetY = 0
        self._trauma  = 0
        return
    end

    self._timer  = self._timer - dt
    -- Chấn thương giảm dần (Trauma decay)
    self._trauma = math.max(0, self._trauma - dt * 1.5)

    -- Shake = trauma^2 * hệ số rung 8 * hướng ngẫu nhiên
    local shake   = self._trauma * self._trauma * 8
    self._offsetX = (math.random() * 2 - 1) * shake
    self._offsetY = (math.random() * 2 - 1) * shake
end

-- Áp dụng phép dịch chuyển tọa độ (Translate)
function ScreenShake:apply()
    love.graphics.push()
    love.graphics.translate(self._offsetX, self._offsetY)
end

-- Khôi phục lại trạng thái vẽ ban đầu
function ScreenShake:unapply()
    love.graphics.pop()
end

-- Kiểm tra xem màn hình có đang rung không
function ScreenShake:isActive()
    return self._timer > 0
end

return ScreenShake
