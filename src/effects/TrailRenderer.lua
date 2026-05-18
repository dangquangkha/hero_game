-- src/effects/TrailRenderer.lua
-- ============================================================
--  TrailRenderer — Hiệu ứng lưu ảnh bóng mờ (after-image trail)
--
--  Thiết kế hướng đối tượng (OOP):
--    - Cho phép bất kỳ thực thể nào (Player, Boss, Enemies)
--      tạo vết bóng mờ khi di chuyển nhanh.
--    - Hoàn toàn tự động quản lý mảng mẫu (samples), cập nhật
--      fade out và render vết vẽ.
-- ============================================================

local class = require 'libs.middleclass.middleclass'
local TrailRenderer = class('TrailRenderer')

---@param config table?
---   config.sampleInterval number  (Mặc định 0.04s) Tần suất lấy mẫu
---   config.maxSamples     number  (Mặc định 8) Số lượng bóng mờ tối đa
---   config.fadeMult       number  (Mặc định 2.5) Tốc độ fade alpha
---   config.alphaStart     number  (Mặc định 0.5) Độ mờ ban đầu của bóng
---   config.alphaFactor    number  (Mặc định 0.6) Hệ số nhân alpha tổng thể
---   config.color          table   (Mặc định {0, 0.4, 0.9}) Bảng màu RGB [0..1]
function TrailRenderer:initialize(config)
    local cfg = config or {}

    self.sampleInterval   = cfg.sampleInterval or 0.04
    self.maxSamples       = cfg.maxSamples     or 8
    self.fadeMult         = cfg.fadeMult       or 2.5
    self.alphaStart       = cfg.alphaStart     or 0.5
    self.alphaFactor      = cfg.alphaFactor    or 0.6
    self.color            = cfg.color          or { 0, 0.4, 0.9 }

    self._samples         = {}
    self._timer           = 0
end

---Cập nhật logic lấy mẫu và fade của Trail
---@param dt number delta time
---@param x number tọa độ X thực thể
---@param y number tọa độ Y thực thể
---@param w number chiều rộng thực thể
---@param h number chiều cao thực thể
---@param speed number vận tốc di chuyển hiện tại
function TrailRenderer:update(dt, x, y, w, h, speed)
    -- Cập nhật fade out của các bóng mờ cũ
    for i = #self._samples, 1, -1 do
        local sample = self._samples[i]
        sample.alpha = sample.alpha - dt * self.fadeMult
        if sample.alpha <= 0 then
            table.remove(self._samples, i)
        end
    end

    -- Lấy mẫu bóng mờ mới nếu di chuyển nhanh hơn ngưỡng tối thiểu
    self._timer = self._timer + dt
    if self._timer >= self.sampleInterval then
        self._timer = 0
        if speed > 5 then
            table.insert(self._samples, {
                x     = x,
                y     = y,
                w     = w,
                h     = h,
                alpha = self.alphaStart,
            })
            if #self._samples > self.maxSamples then
                table.remove(self._samples, 1)
            end
        end
    end
end

---Vẽ hiệu ứng bóng mờ trail
---@param customColor table? Màu sắc ghi đè tùy chọn {r, g, b}
function TrailRenderer:draw(customColor)
    local col = customColor or self.color
    for _, sample in ipairs(self._samples) do
        love.graphics.setColor(col[1], col[2], col[3], sample.alpha * self.alphaFactor)
        love.graphics.rectangle("fill",
            sample.x - sample.w * 0.5,
            sample.y - sample.h * 0.5,
            sample.w, sample.h)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

---Xóa sạch các bóng mờ hiện tại (ví dụ: khi chết hoặc reset màn)
function TrailRenderer:reset()
    self._samples = {}
    self._timer   = 0
end

return TrailRenderer
