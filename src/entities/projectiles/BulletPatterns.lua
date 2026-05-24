-- ============================================================
-- FILE: your-game/src/entities/projectiles/BulletPatterns.lua
-- MỤC ĐÍCH: Thư viện các kiểu bắn đạn (patterns) cho Boss
-- TÁC GIẢ: [Tên bạn]
-- ============================================================
--
-- KIẾN THỨC NỀN TẢNG CẦN BIẾT TRƯỚC KHI ĐỌC FILE NÀY:
-- ┌─────────────────────────────────────────────────────┐
-- │  HỆ TỌA ĐỘ TRONG GAME (khác với toán học thông thường!)
-- │                                                     │
-- │  (0,0) ──────────── X tăng dần ──────────→         │
-- │    │                                                │
-- │    │  Y tăng dần (đi XUỐNG, không phải lên!)        │
-- │    ↓                                                │
-- │                                                     │
-- │  → Góc 0 rad   = bắn sang PHẢI                     │
-- │  → Góc π/2 rad = bắn xuống DƯỚI  (≈ 1.57)          │
-- │  → Góc π rad   = bắn sang TRÁI   (≈ 3.14)          │
-- │  → Góc 3π/2    = bắn lên TRÊN    (≈ 4.71)          │
-- └─────────────────────────────────────────────────────┘
--
-- GÓC TRONG LUA: Dùng RADIAN (không phải độ)
--   1 vòng tròn đầy = 360° = 2π radian ≈ 6.28 radian
--   Công thức đổi: radian = độ × (π / 180)
--
-- ============================================================

local BulletPatterns = {}

-- ============================================================
-- IMPORT (NẠP) CÁC MODULE ĐẠN ĐÃ ĐƯỢC ĐỊNH NGHĨA SẴN
-- ============================================================
-- require() trong Lua hoạt động giống import trong Python / Java
-- Nó tìm file .lua theo đường dẫn và trả về giá trị module đó export ra

local Bullet       = require 'src.entities.projectiles.Bullet'
-- Bullet: Đạn bình thường, bay thẳng theo một góc cố định

local HomingBullet = require 'src.entities.projectiles.HomingBullet'
-- HomingBullet: Đạn tự dẫn đường (homing), tự xoay về phía player

local LaserBeam    = require 'src.entities.projectiles.LaserBeam'
-- LaserBeam: Tia laser, KHÔNG phải đạn bay – nó là một beam tồn tại theo thời gian

local EdgeLaser    = require 'src.entities.projectiles.EdgeLaser'
-- EdgeLaser: Laser phát ra từ viền màn hình

local GiantVerticalLaser = require 'src.entities.projectiles.GiantVerticalLaser'
-- GiantVerticalLaser: Laser khổng lồ bắn từ trên xuống chừa khoảng an toàn ở hai bên mép


-- ============================================================
-- GIẢI THÍCH THAM SỐ CHUNG (dùng xuyên suốt tất cả các hàm)
-- ============================================================
--[[
    manager  : Object BulletManager – chịu trách nhiệm quản lý pool đạn.
               Gọi manager:add(bullet) để đưa đạn vào màn hình.
               (Pool = bể chứa đạn, tái sử dụng object thay vì tạo mới liên tục)

    x, y     : Tọa độ xuất phát của đạn – thường là vị trí Boss hoặc họng súng Boss.

    properties : Bảng (table) Lua chứa các thông số tùy chỉnh của viên đạn, ví dụ:
                 {
                     color     = {1, 0, 0, 1},  -- Màu RGBA (Red=1, Green=0, Blue=0, Alpha=1)
                     damage    = 10,             -- Sát thương gây ra
                     size      = 5,             -- Bán kính / kích thước đạn
                     isHoming  = false,         -- Có phải đạn homing không?
                 }
]]


-- ============================================================
-- 1. CIRCLE BURST – Bắn tỏa tròn đều về mọi hướng
-- ============================================================
-- DÙNG CHO: Boss Petal Orb (Phase 1)
-- HÌNH DUNG: Như một vụ nổ pháo hoa – đạn bay ra đều nhau 360°
--
-- THAM SỐ:
--   count  : Số viên đạn (ví dụ: 8 → mỗi viên cách nhau 45°)
--   speed  : Tốc độ bay của mỗi viên đạn
--
-- TOÁN HỌC: Chia đều vòng tròn
--   Tổng góc 1 vòng = 2π radian
--   Góc giữa 2 viên liên tiếp = 2π / count
--
--   Viên thứ i sẽ bắn theo góc: angle_i = (i - 1) × angleStep
--   (i - 1) vì Lua đếm từ 1, nhưng viên đầu tiên bắn ở góc 0)
-- ============================================================
function BulletPatterns.circleBurst(manager, x, y, count, speed, properties)

    -- Tính bước góc: chia 360° (= 2π radian) thành `count` phần bằng nhau
    -- Ví dụ: count=8 → angleStep = 2π/8 = π/4 ≈ 0.785 radian ≈ 45°
    local angleStep = (2 * math.pi) / count

    -- Vòng lặp tạo từng viên đạn
    for i = 1, count do

        -- Tính góc của viên đạn thứ i
        -- i=1 → angle=0     (bắn sang phải)
        -- i=2 → angle=45°   (bắn chéo phải-xuống) v.v.
        local angle = (i - 1) * angleStep

        -- Tạo đạn tại vị trí (x, y), bắn theo góc `angle` với tốc độ `speed`
        local bullet = Bullet(x, y, angle, speed, properties)

        -- Đưa viên đạn vào hàng đợi của manager để được xử lý và vẽ lên màn hình
        manager:add(bullet)
    end
end


-- ============================================================
-- 2. CONE – Bắn hình nón (chùm đạn) nhắm về phía player
-- ============================================================
-- DÙNG CHO: Boss Needle Dart (Phase 1)
-- HÌNH DUNG: Như họng súng bắn ra một chùm đạn hình tam giác,
--            chùm đạn này nhắm thẳng vào vị trí hiện tại của player.
--
-- THAM SỐ:
--   targetX, targetY : Tọa độ của player (mục tiêu)
--   count            : Số viên đạn trong chùm
--   spreadAngle      : Góc mở rộng của chùm (radian)
--                      Ví dụ: π/4 (45°) → chùm khá hẹp
--                             π   (180°) → chùm rất rộng
--   speed            : Tốc độ đạn
--
-- TOÁN HỌC SỬ DỤNG:
--
--   [1] math.atan(dy, dx) – Tìm góc nhắm vào mục tiêu
--       Cho biết góc (radian) từ điểm (x,y) đến điểm (targetX, targetY)
--       dy = targetY - y  (hiệu tọa độ Y)
--       dx = targetX - x  (hiệu tọa độ X)
--       → Trả về góc trong khoảng [-π, π]
--
--   [2] Phân bổ đạn đối xứng quanh tâm chùm:
--       startAngle = baseAngle - (spreadAngle / 2)
--       ┌──────────────────────────────────┐
--       │     [viên 1]...[giữa]...[viên n] │
--       │     ←── spreadAngle/2 ──→        │
--       │                  ↑               │
--       │              baseAngle           │
--       └──────────────────────────────────┘
-- ============================================================
function BulletPatterns.cone(manager, x, y, targetX, targetY, count, spreadAngle, speed, properties)

    -- [1] Tính góc trung tâm (baseAngle): góc từ Boss nhắm thẳng vào player
    --     math.atan trả về góc dựa trên tọa độ tương đối (dy, dx)
    local baseAngle = math.atan2(targetY - y, targetX - x)

    -- [2] Tính góc bắt đầu của viên đạn ngoài cùng bên TRÁI chùm
    --     Chúng ta đặt viên đầu ở nửa bên trái, rồi trải đều sang phải
    local startAngle = baseAngle - (spreadAngle / 2)

    -- [3] Tính bước góc giữa các viên đạn trong chùm
    --     Nếu count=1 → chỉ có 1 viên, tránh chia cho 0 bằng `(count - 1) or 1`
    local angleStep = spreadAngle / (count > 1 and (count - 1) or 1)

    -- [4] Tạo từng viên đạn trong chùm
    for i = 1, count do
        -- Viên thứ i nằm ở góc: startAngle + (i-1) × bướcGóc
        -- i=1 → startAngle (viên ngoài cùng trái)
        -- i=count → startAngle + spreadAngle = baseAngle + spreadAngle/2 (viên ngoài cùng phải)
        local angle = startAngle + (i - 1) * angleStep

        local bullet = Bullet(x, y, angle, speed, properties)
        manager:add(bullet)
    end
end

-- ============================================================
-- HELPER NỘI BỘ: _applyBounce
-- ============================================================
-- Gắn logic nảy tường vào một viên đạn bất kỳ.
-- Dùng kỹ thuật Wrapping: lưu hàm update gốc, ghi đè bằng hàm
-- mới có thêm vòng đời (lifetime) và phản xạ tường (bouncing).
--
-- Quy ước tên bắt đầu bằng _ = hàm nội bộ, KHÔNG gọi từ ngoài BulletPatterns.
--
-- Tham số props hỗ trợ:
--   bounceCount : số lần nảy tối đa           (mặc định 3)
--   lifetime    : thời gian sống (giây)        (mặc định 6.0)
--   restitution : hệ số giữ tốc độ sau nảy     (mặc định 1.0)
--   screenW/H   : kích thước vùng nảy (pixel)  (mặc định 800/600)
-- ============================================================
local function _applyBounce(bullet, props)
    bullet.bounceLeft  = props.bounceCount or 3
    bullet.lifetime    = props.lifetime    or 6.0
    bullet.restitution = props.restitution or 1.0
    bullet.screenW     = props.screenW     or 800
    bullet.screenH     = props.screenH     or 600

    -- [QUAN TRỌNG] Vô hiệu hóa checkOutOfBounds của Projectile.
    -- Nếu để nguyên, Projectile sẽ hủy đạn ngay khi vượt biên,
    -- trước khi code nảy tường bên dưới kịp đảo góc và kéo đạn trở lại.
    bullet.checkOutOfBounds = function() end

    local originalUpdate = bullet.update

    bullet.update = function(self, dt)
        -- Bảo vệ: nếu đạn đã bị hủy từ frame trước, không xử lý tiếp.
        -- Tránh trường hợp manager chưa kịp xóa mà update vẫn được gọi.
        if self.isDead then return end

        -- BƯỚC 1: VÒNG ĐỜI
        self.lifetime = self.lifetime - dt
        if self.lifetime <= 0 then
            self:destroy()
            return
        end

        -- BƯỚC 2: LOGIC GỐC (delay, gia tốc, di chuyển)
        originalUpdate(self, dt)

        -- Kiểm tra lần nữa sau originalUpdate: nếu có lý do nào khác
        -- khiến đạn bị hủy bên trong originalUpdate thì dừng lại.
        if self.isDead then return end

        -- BƯỚC 3: PHÁT HIỆN NẢY TƯỜNG
        local bounced = false

        if self.x < 0 then
            self.x     = math.abs(self.x)   -- An toàn hơn -self.x khi x = -0
            self.angle = math.pi - self.angle
            bounced    = true
        elseif self.x > self.screenW then
            self.x     = 2 * self.screenW - self.x
            self.angle = math.pi - self.angle
            bounced    = true
        end

        if self.y < 0 then
            self.y     = math.abs(self.y)
            self.angle = -self.angle
            bounced    = true
        elseif self.y > self.screenH then
            self.y     = 2 * self.screenH - self.y
            self.angle = -self.angle
            bounced    = true
        end

        -- BƯỚC 4: HẬU XỬ LÝ KHI ĐẠN NẢY
        if bounced then
            -- [SỬA LỖI CRASH] Kiểm tra nan/inf trước khi chuẩn hóa.
            -- Nếu góc không hợp lệ (nan hoặc inf), reset về 0 thay vì
            -- để vòng while chạy vô hạn → đây là nguyên nhân shutdown màn hình.
            if self.angle ~= self.angle or   -- nan: giá trị không bằng chính nó
               self.angle == math.huge or    -- +inf
               self.angle == -math.huge then -- -inf
                self.angle = 0
            else
                -- Chuẩn hóa an toàn: góc hợp lệ mới chạy vào đây
                while self.angle >  math.pi do self.angle = self.angle - 2 * math.pi end
                while self.angle < -math.pi do self.angle = self.angle + 2 * math.pi end
            end

            self.speed      = self.speed * self.restitution
            self.bounceLeft = self.bounceLeft - 1
            if self.bounceLeft <= 0 then
                self:destroy()
            end
        end
    end
end


-- ============================================================
-- 3. SCATTER – Bắn rải rác ngẫu nhiên, tùy chọn nảy tường
-- ============================================================
-- HÌNH DUNG: Như bắn đạn ghém – mỗi viên bay theo hướng ngẫu nhiên
--            chủ yếu hướng xuống dưới.
--
-- TÍNH NĂNG NẢY TƯỜNG (tùy chọn):
--   Không truyền bounceCount → đạn bay bình thường, ra màn hình là mất.
--   Truyền bounceCount = N   → đạn tự động nảy N lần trước khi biến mất.
--
-- TOÁN HỌC – Công thức góc ngẫu nhiên hướng xuống:
--   randomAngle = math.random() × π + (π/2 − 0.5)
--
--   math.random() ∈ [0, 1)
--   × π           → kéo dài thành [0, π]  (nửa dưới vòng tròn đơn vị)
--   + π/2 − 0.5   → dịch vùng góc về phía thẳng xuống (≈ 90° trong hệ Y-down)
--   Kết quả: đạn rải theo cung hướng xuống, lệch trái/phải ngẫu nhiên
--
-- THAM SỐ:
--   manager          : Trình quản lý đạn
--   x, y             : Tọa độ điểm bắn
--   count            : Số viên đạn
--   speedMin/speedMax: Khoảng tốc độ ngẫu nhiên [speedMin, speedMax] (pixel/giây)
--   properties       : Bảng tùy chọn – mọi props của Bullet đều dùng được, thêm:
--     bounceCount : (tùy chọn) số lần nảy → BẬT chế độ bouncing
--     lifetime    : thời gian sống nếu có bouncing    (mặc định 6.0)
--     restitution : hệ số mất tốc khi nảy             (mặc định 1.0)
--     screenW/H   : kích thước vùng nảy (pixel)       (mặc định SCREEN_W/H)
-- ============================================================
function BulletPatterns.scatter(manager, x, y, count, speedMin, speedMax, properties)
    local props = properties or {}

    -- Chỉ cần có bounceCount trong props là bật chế độ nảy tường.
    -- nil = không truyền vào = chế độ bình thường, không nảy.
    local wantBounce = (props.bounceCount ~= nil)

    for i = 1, count do
        -- Góc ngẫu nhiên hướng xuống (xem giải thích toán học ở header trên)
        local randomAngle = math.random() * math.pi + (math.pi / 2) - 0.5

        -- Tốc độ ngẫu nhiên trong [speedMin, speedMax]
        local randomSpeed = math.random(speedMin, speedMax)

        local bullet = Bullet(x, y, randomAngle, randomSpeed, props)

        -- Nếu muốn nảy: gắn thêm logic qua helper dùng chung.
        -- Nếu không:    đạn hoạt động y hệt code cũ, không thay đổi gì.
        if wantBounce then
            _applyBounce(bullet, props)
        end

        manager:add(bullet)
    end
end


-- ============================================================
-- 7. BOUNCING SPREAD – Bắn chùm đạn nảy tường (rút gọn)
-- ============================================================
-- Logic nảy tường đã được chuyển vào _applyBounce dùng chung.
-- Hàm này chỉ còn lo tính toán góc chùm và tạo đạn.
--
-- TOÁN HỌC – Phân bổ góc chùm đều:
--   baseAngle  = atan2(Δy, Δx)            → hướng thẳng tới mục tiêu
--   startAngle = baseAngle − spreadAngle/2 → viên ngoài cùng trái
--   angleStep  = spreadAngle / (count − 1) → bước góc giữa 2 viên liên tiếp
--   angle[i]   = startAngle + (i−1) × angleStep
-- ============================================================
function BulletPatterns.bouncingSpread(manager, x, y, targetX, targetY, count, spreadAngle, speed, properties)
    local props = properties or {}

    local baseAngle  = math.atan2(targetY - y, targetX - x)
    local startAngle = baseAngle - (spreadAngle / 2)
    -- Nếu count = 1: chia 1 thay vì 0 → viên duy nhất bắn thẳng baseAngle
    local angleStep  = spreadAngle / (count > 1 and (count - 1) or 1)

    for i = 1, count do
        local angle  = startAngle + (i - 1) * angleStep
        local bullet = Bullet(x, y, angle, speed, props)

        -- Gắn logic nảy tường qua helper dùng chung với scatter.
        -- props.bounceCount điều khiển số lần nảy (truyền từ DemonKing.lua).
        _applyBounce(bullet, props)

        manager:add(bullet)
    end
end
-- ============================================================
-- 4. RAIN – Mưa đạn rơi từ trên xuống (trải đều theo chiều ngang)
-- ============================================================
-- DÙNG CHO: Boss Tracking Wisp (Phase 1), Shattered Soul (Phase 3)
-- HÌNH DUNG: Các viên đạn xuất hiện ở hàng ngang phía trên màn hình,
--            rồi đồng loạt rơi thẳng xuống như màn mưa.
--
-- THAM SỐ:
--   startX : Tọa độ X điểm bắt đầu phân bổ đạn (thường là cạnh trái màn hình)
--   startY : Tọa độ Y hàng xuất phát (thường là đỉnh màn hình, Y rất nhỏ)
--   width  : Chiều rộng vùng mưa (pixels)
--   count  : Số viên đạn (= số cột mưa)
--   speed  : Tốc độ rơi
--
-- TOÁN HỌC:
--   Khoảng cách giữa các viên đạn theo trục X = width / count
--   Tọa độ X của viên thứ i = startX + (i - 1) × stepX
--
--   Đạn rơi thẳng xuống → góc = π/2 radian = 90°
--   (Vì trong hệ tọa độ game, Y tăng là đi xuống, góc π/2 = xuống dưới)
--
-- ĐẶC BIỆT: Hỗ trợ 2 loại đạn dựa vào properties.isHoming:
--   - false (mặc định): Đạn thường, rơi thẳng
--   - true            : Đạn homing, vừa rơi vừa tự xoay về phía player
-- ============================================================
function BulletPatterns.rain(manager, startX, startY, width, count, speed, properties)

    -- Tính khoảng cách X giữa các điểm spawn đạn
    -- Ví dụ: width=800, count=10 → stepX=80 (cứ 80px có 1 viên)
    local stepX = width / count

    for i = 1, count do

        -- Tính tọa độ X của viên đạn thứ i
        -- i=1 → spawnX = startX + 0     (viên đầu tiên ở vị trí bắt đầu)
        -- i=2 → spawnX = startX + stepX (viên kế tiếp cách một bước)
        local spawnX = startX + (i - 1) * stepX

        -- Góc rơi thẳng xuống = π/2 radian (90°)
        -- Trong game: góc này tương ứng với vector (0, 1) – hướng xuống Y+
        local angle = math.pi / 2

        -- Quyết định tạo loại đạn nào dựa vào thuộc tính isHoming
        local bullet
        if properties.isHoming then
            -- HomingBullet: Tự dẫn hướng, cần biết target sau khi tạo
            bullet = HomingBullet(spawnX, startY, angle, speed, properties)
        else
            -- Bullet thường: Bay thẳng, không thay đổi hướng
            bullet = Bullet(spawnX, startY, angle, speed, properties)
        end

        manager:add(bullet)
    end
end


-- ============================================================
-- 5. SPIRAL PULSE – Bắn xoắn ốc (nhiều luồng quay liên tục)
-- ============================================================
-- DÙNG CHO: Boss Phantom Dagger (Phase 2), Vortex Ribbon (Phase 3)
-- HÌNH DUNG: Như bánh xe đang quay – mỗi "căm xe" là một luồng đạn,
--            vì Boss liên tục gọi hàm này với góc tăng dần, đạn tạo thành xoắn ốc
--
-- ⚠️ LƯU Ý QUAN TRỌNG VỀ CÁCH DÙNG:
--   Hàm này KHÔNG tự quay. Boss phải tự tăng currentAngle mỗi frame:
--
--   -- Trong Boss:update(dt):
--   self.spiralAngle = self.spiralAngle + rotationSpeed * dt
--   BulletPatterns.spiralPulse(manager, x, y, 3, self.spiralAngle, speed, props)
--
--   dt (delta time): Thời gian (giây) kể từ frame trước.
--   Nhân tốc độ với dt để animation mượt mà dù FPS thay đổi.
--
-- THAM SỐ:
--   arms         : Số luồng xoắn (số "cánh"). Ví dụ: 2=xoắn đôi, 3=xoắn ba
--   currentAngle : Góc hiện tại của luồng đầu tiên (tăng dần mỗi frame)
--
-- TOÁN HỌC:
--   Các luồng được phân bổ ĐỀU NHAU quanh vòng tròn:
--   Góc của luồng thứ i = currentAngle + (i - 1) × (2π / arms)
--
--   Ví dụ 3 luồng: cách nhau 120° = 2π/3 ≈ 2.094 radian
--   Luồng 1: currentAngle + 0°
--   Luồng 2: currentAngle + 120°
--   Luồng 3: currentAngle + 240°
-- ============================================================
function BulletPatterns.spiralPulse(manager, x, y, arms, currentAngle, speed, properties)

    -- Góc giữa 2 luồng liên tiếp để phân bổ đều 360°
    local angleStep = (2 * math.pi) / arms

    for i = 1, arms do

        -- Góc của luồng thứ i = góc hiện tại + offset đều nhau
        -- Vì currentAngle liên tục thay đổi bên ngoài → tạo hiệu ứng quay
        local angle = currentAngle + (i - 1) * angleStep

        local bullet = Bullet(x, y, angle, speed, properties)
        manager:add(bullet)
    end
end

-- ============================================================
-- 7. SPAWN LASER – Triệu hồi tia laser
-- ============================================================
-- DÙNG CHO: Boss Laser Lotus (Phase 2)
-- HÌNH DUNG: Khác hoàn toàn với các hàm trên – không tạo ra viên đạn bay,
--            mà tạo ra một "tia sáng" tồn tại trong không gian theo thời gian.
--
-- SỰ KHÁC BIỆT LASER vs BULLET:
--   Bullet → Tạo ra → Bay đi → Va chạm → Biến mất
--   LaserBeam → Tạo ra → Ở yên (gắn với Boss) → Gây sát thương liên tục
--               → Tự biến mất sau một thời gian
--
-- THAM SỐ:
--   sourceBoss  : Object Boss – Laser gắn với Boss, di chuyển theo Boss
--   offsetX/Y   : Vị trí offset so với tâm Boss (điểm phát tia)
--                 Ví dụ: offsetX=-20 → tia xuất phát từ cạnh trái Boss
--   targetAngle : Góc bắn của tia laser (radian)
--
-- LƯU Ý THIẾT KẾ:
--   LaserBeam nhận `sourceBoss` (reference đến Boss object) thay vì tọa độ x,y cố định
--   → Cho phép laser "follow" Boss khi Boss di chuyển trong lúc đang bắn
-- ============================================================
function BulletPatterns.spawnLaser(manager, sourceBoss, offsetX, offsetY, targetAngle, properties)

    -- Tạo một object LaserBeam (không phải Bullet!)
    -- LaserBeam tự quản lý vòng đời, va chạm và hiệu ứng hình ảnh của nó
    local laser = LaserBeam(sourceBoss, offsetX, offsetY, targetAngle, properties)

    -- Thêm laser vào cùng manager với đạn thường
    -- Manager xử lý mọi projectile (đạn + laser) qua cùng interface :add()
    manager:add(laser)
end


-- ============================================================
-- 8. EDGE LASER STORM – Mưa laser từ viền màn hình
-- ============================================================
-- DÙNG CHO: Demon King (Phase 2)
function BulletPatterns.edgeLaserStorm(manager, player)
    local sw = love.graphics.getWidth()
    local sh = love.graphics.getHeight()
    
    local numLasers = 20
    
    for i = 1, numLasers do
        local edge = math.random(1, 4) -- 1: Top, 2: Right, 3: Bottom, 4: Left
        local x, y = 0, 0
        
        if edge == 1 then
            x = math.random(0, sw)
            y = -10
        elseif edge == 2 then
            x = sw + 10
            y = math.random(0, sh)
        elseif edge == 3 then
            x = math.random(0, sw)
            y = sh + 10
        else
            x = -10
            y = math.random(0, sh)
        end
        
        local targetX, targetY = 0, 0
        if i <= 2 then
            -- 2 tia nhắm thẳng vào player
            targetX, targetY = player.x, player.y
        else
            -- 18 tia nhắm ngẫu nhiên vào trong màn hình
            targetX = math.random(0, sw)
            targetY = math.random(0, sh)
        end
        
        local angle = math.atan2(targetY - y, targetX - x)
        
        -- Gọi EdgeLaser
        local laser = EdgeLaser(x, y, angle, { width = 15, telegraph = 1.0, duration = 1.5, color = {1, 0.2, 0.5} })
        manager:add(laser)
    end
end

-- ============================================================
-- 9. GIANT VERTICAL LASER – Laser khổng lồ từ trên xuống
-- ============================================================
-- DÙNG CHO: Demon King (Phase 2)
function BulletPatterns.giantVerticalLaser(manager, properties)
    local sw = love.graphics.getWidth()
    -- Tọa độ x = chính giữa màn hình, y = 0
    local x = sw / 2
    local y = 0
    
    -- Góc bắn = math.pi / 2 (bắn thẳng xuống)
    local angle = math.pi / 2
    
    -- Tạo laser
    local laser = GiantVerticalLaser(x, y, angle, properties)
    manager:add(laser)
end

-- ============================================================
-- EXPORT MODULE
-- ============================================================
-- Trả về bảng BulletPatterns để các file khác có thể dùng:
--
--   local BulletPatterns = require 'src.entities.projectiles.BulletPatterns'
--   BulletPatterns.circleBurst(manager, boss.x, boss.y, 12, 200, props)
-- ============================================================
return BulletPatterns