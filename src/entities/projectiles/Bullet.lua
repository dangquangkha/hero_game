-- =============================================================================
-- BULLET CLASS (LỚP VIÊN ĐẠN)
-- =============================================================================
-- Mô tả: Thừa kế từ Projectile. Dùng để tạo ra các loại đạn cụ thể trong game.
-- Tính năng nổi bật: Hỗ trợ thời gian trễ (delay), tăng tốc (acceleration),
-- và hiệu ứng nhấp nháy cảnh báo (telegraph).
-- =============================================================================

local class = require 'libs.middleclass.middleclass' -- Đảm bảo bạn đã cài đặt thư viện middleclass

-- Import (nạp) lớp cha Projectile vào để sử dụng
local Projectile = require 'src.entities.base.Projectile'

-- Khởi tạo class Bullet KẾ THỪA từ Projectile
-- Giúp Bullet tự động có sẵn các biến x, y, angle, speed và hàm checkOutOfBounds.
local Bullet = class('Bullet', Projectile)

--- Hàm khởi tạo của viên đạn
-- @param x, y, angle, speed: Các thông số cơ bản truyền cho lớp cha.
-- @param properties: Một bảng (table) chứa các tùy chỉnh đặc biệt cho viên đạn.
function Bullet:initialize(x, y, angle, speed, properties)
    -- [BƯỚC 1] Gọi constructor của lớp cha (Projectile) để thiết lập vị trí và vận tốc cơ bản
    Projectile.initialize(self, x, y, angle, speed)
    
    -- Nếu người dùng không truyền bảng properties vào, ta tự tạo một bảng rỗng {}
    properties = properties or {}
    
    -- [BƯỚC 2] Khởi tạo các thuộc tính chiến đấu
    self.damage = properties.damage or 1 -- Sát thương gây ra cho người chơi (giảm từ 10 xuống 1 để phù hợp với 5 HP của player)
    
    -- [BƯỚC 3] Khởi tạo thuộc tính hiển thị (Visuals)
    self.radius = properties.radius or 5           -- Kích thước viên đạn
    self.color = properties.color or {1, 1, 1}     -- Màu sắc mặc định là màu trắng
    self.shape = properties.shape or "circle"      -- Hình dáng: "circle" (tròn) hoặc "needle" (kim)
    
    -- [BƯỚC 3.5] Giao diện Ghosting Trail
    self.trail = {}
    self.isAdditive = true -- Báo cho BulletManager vẽ đạn bằng Additive Blending
    -- Texture mặc định là 64x64, tâm 32. Scale sao cho bằng radius.
    self.glowScale = properties.glowScale or (self.radius * 2.5 / 32)
    self.coreScale = properties.coreScale or (self.radius / 32)
    
    -- [BƯỚC 4] Logic Danmaku tiêu chuẩn (Cơ chế di chuyển đặc biệt)
    self.delayTimer = properties.delay or 0        -- Thời gian chờ (đứng im nhấp nháy) trước khi bắn đi
    self.acceleration = properties.acceleration or 0 -- Gia tốc (đạn bay nhanh dần hoặc chậm dần)
    self.maxSpeed = properties.maxSpeed or 1000    -- Giới hạn tốc độ tối đa (để đạn không bay quá nhanh)
end

--- Hàm cập nhật logic viên đạn mỗi khung hình
function Bullet:update(dt)
    -- [BƯỚC 1] Xử lý thời gian chờ (Delay)
    -- Nếu đạn đang trong trạng thái chờ, nó chỉ lơ lửng tại chỗ và nhấp nháy
    if self.delayTimer > 0 then
        self.delayTimer = self.delayTimer - dt
        -- Vẫn phải tăng đồng hồ thời gian sống của viên đạn
        self.timer = self.timer + dt 
        return -- Kết thúc hàm sớm ở đây để đạn KHÔNG chạy đoạn code di chuyển phía dưới
    end
    
    -- [BƯỚC 2] Cập nhật vận tốc nếu đạn có gia tốc
    if self.acceleration ~= 0 then
        self.speed = self.speed + self.acceleration * dt
        
        -- Chặn trên: Đảm bảo tốc độ không vượt quá giới hạn tối đa cho phép
        if self.speed > self.maxSpeed then
            self.speed = self.maxSpeed
        end
    end
    
    -- [BƯỚC 3] Gọi hàm update của lớp cha (Projectile)
    -- Thừa kế lại toàn bộ phép tính lượng giác (Cos, Sin) để di chuyển và tự hủy khi ra ngoài màn hình
    Projectile.update(self, dt)
    
    -- [BƯỚC 4] Ghi lại vị trí cho Ghosting Trail
    table.insert(self.trail, 1, {x = self.x, y = self.y})
    -- Xóa bóng mờ cũ nhất nếu vượt quá 5 vị trí
    if #self.trail > 5 then
        table.remove(self.trail)
    end
end

--- Hàm vẽ viên đạn lên màn hình
function Bullet:draw(glowImg)
    -- Nếu không có glowImg (đạn vẽ độc lập ngoài quản lý), xài cách cổ điển
    if not glowImg then
        self:_drawClassic()
        return
    end

    local alphaMult = 1
    if self.delayTimer > 0 then
        alphaMult = (math.sin(love.timer.getTime() * 20) + 1) / 2
    end
    
    -- 1. Vẽ Ghosting Trail (Vệt bóng mờ phía sau)
    -- Lặp ngược từ cuối mảng lên đầu để vẽ bóng cũ nhất dưới cùng
    for i = #self.trail, 1, -1 do
        local pos = self.trail[i]
        local fraction = (#self.trail - i + 1) / #self.trail -- Mờ dần: 0.2, 0.4, 0.6, 0.8, 1.0
        local tAlpha = 0.5 * fraction * alphaMult
        local tScale = self.glowScale * (0.3 + 0.7 * fraction)
        
        love.graphics.setColor(self.color[1], self.color[2], self.color[3], tAlpha)
        love.graphics.draw(glowImg, pos.x, pos.y, 0, tScale, tScale, 32, 32)
    end
    
    -- 2. Vẽ Hào quang hiện tại (Glow)
    love.graphics.setColor(self.color[1], self.color[2], self.color[3], 0.8 * alphaMult)
    love.graphics.draw(glowImg, self.x, self.y, 0, self.glowScale, self.glowScale, 32, 32)
    
    -- 3. Vẽ Lõi sáng (Core) hiện tại bằng màu trắng đục
    love.graphics.setColor(1, 1, 1, 1 * alphaMult)
    love.graphics.draw(glowImg, self.x, self.y, 0, self.coreScale, self.coreScale, 32, 32)
end

function Bullet:_drawClassic()
    if self.delayTimer > 0 then
        local alpha = (math.sin(love.timer.getTime() * 20) + 1) / 2
        love.graphics.setColor(self.color[1], self.color[2], self.color[3], alpha)
    else
        love.graphics.setColor(self.color)
    end
    
    if self.shape == "needle" then
        love.graphics.push()
        love.graphics.translate(self.x, self.y)
        love.graphics.rotate(self.angle)
        love.graphics.polygon("fill", -self.radius*2, 0, 0, -self.radius/2, self.radius*2, 0, 0, self.radius/2)
        love.graphics.pop()
    else
        love.graphics.circle("fill", self.x, self.y, self.radius)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Trả về bảng class để các file khác có thể require()
return Bullet