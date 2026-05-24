-- your-game/src/entities/bosses/types/DemonKing.lua

local class = require 'libs.middleclass.middleclass' -- Đảm bảo bạn đã cài đặt thư viện middleclass
-- Import lớp cha
local Boss = require 'src.entities.bosses.Boss'
local BulletPatterns = require 'src.entities.projectiles.BulletPatterns'

-- Kế thừa từ Base Boss
local DemonKing = class('DemonKing', Boss)


function DemonKing:initialize(x, y, combatManager)
    -- Gọi constructor của lớp cha và truyền vào HP đặc thù của Demon King (Ví dụ: 3000)
    Boss.initialize(self, x, y, combatManager, 3000)
    
    -- Nếu muốn Demon King có ngưỡng chuyển phase khác biệt (VD: 70% và 40%),
    -- bạn hoàn toàn có thể ghi đè tại đây:
    -- self.phaseManager:setThresholds({{hpRatio = 0.7, phase = 2}, {hpRatio = 0.4, phase = 3}})
    -- Trong DemonKing:initialize, thêm:
    self.burstQueue = {}  -- Hàng đợi các loạt bắn chờ thực hiện
    self.burstTimer = 0   -- Đồng hồ đếm xuống đến loạt tiếp theo
    
    self.phase2LaserTimer = 0 -- Khởi tạo ngay lập tức lúc đầu, hoặc dùng 3.0 để delay đợt đầu tiên
end

-- Thêm hàm helper vào DemonKing để lên lịch burst:
-- Hàm này KHÔNG bắn ngay – chỉ đẩy vào hàng đợi với thời gian chờ.
-- 'delay' là số giây tính từ LÚC GỌI HÀM NÀY đến khi loạt đó thực sự bắn.
function DemonKing:scheduleBurst(delay, fn)
    table.insert(self.burstQueue, {timer = delay, action = fn})
end

-- Trong DemonKing:update(dt), thêm đoạn xử lý hàng đợi:
function DemonKing:update(dt)
    -- Gọi update của lớp cha trước
    Boss.update(self, dt)

    -- Xử lý hàng đợi burst: đếm ngược từng loạt, bắn khi đến giờ
    for i = #self.burstQueue, 1, -1 do
        local burst = self.burstQueue[i]
        burst.timer = burst.timer - dt
        if burst.timer <= 0 then
            burst.action()                  -- Thực thi loạt bắn
            table.remove(self.burstQueue, i) -- Xóa khỏi hàng đợi
        end
    end
    
    -- Mưa Laser độc lập chạy xuyên suốt Phase 2
    if self:getCurrentPhase() == 2 then
        self.phase2LaserTimer = self.phase2LaserTimer - dt
        if self.phase2LaserTimer <= 0 then
            BulletPatterns.edgeLaserStorm(self.combatManager.bulletManager, self.combatManager.player)
            self.phase2LaserTimer = 3.0 -- Lặp lại sau mỗi 3 giây
        end
    end
end

-- Ghi đè hàm Hook khi chuyển Phase
function DemonKing:onPhaseChange(newPhase)
    -- Gọi logic dọn dẹp đạn cơ bản của lớp cha
    Boss.onPhaseChange(self, newPhase)
    
    -- Áp dụng thay đổi độ khó đặc thù của Demon King
    if newPhase == 2 then
        self.attackCooldown = 1.5 -- Đánh nhanh hơn
    elseif newPhase == 3 then
        self.attackCooldown = 0.8 -- Điên cuồng (Bullet Hell)
    end
end

-- Ghi đè hàm gọi đòn tấn công
function DemonKing:castAttack()
    self.state = "attacking"
    local player = self.combatManager.player
    local bManager = self.combatManager.bulletManager
    
    -- Lấy Phase hiện tại thông qua hàm của lớp cha
    local currentPhase = self:getCurrentPhase()
    
    -- Lựa chọn list chiêu thức dựa trên Phase
    if currentPhase == 1 then
        self:executePhase1Attacks(bManager, player)
    elseif currentPhase == 2 then
        self:executePhase2Attacks(bManager, player)
    elseif currentPhase == 3 then
        self:executePhase3Attacks(bManager, player)
    end
    
    -- Xoay vòng bộ 6 chiêu thức tuần tự
    self.currentAttackIndex = self.currentAttackIndex + 1
    if self.currentAttackIndex > 6 then
        self.currentAttackIndex = 1
    end
    
    self.state = "idle"
end

-- ==========================================
-- DANH SÁCH CHIÊU THỨC TỪNG PHASE
-- ==========================================

function DemonKing:executePhase1Attacks(bManager, player)
    local idx = self.currentAttackIndex
    
    if idx == 1 then
        -- ============================================================
        -- CHIÊU 1: PETAL ORB – Hoa sen đạn (Vòng tròn 48 tia)
        -- ============================================================
        -- Bắn 48 viên đạn tỏa đều ra mọi hướng như cánh hoa nở.
        -- Vì bắn đều 360°, người chơi BUỘC phải di chuyển luồn qua kẽ hở.
        --
        -- Công thức góc: mỗi viên cách nhau 360°/48 = 7.5°
        -- (Tính nội bộ bởi circleBurst: angleStep = 2π / count)
        --
        -- Tham số:
        --   bManager      : Trình quản lý đạn
        --   self.x, self.y: Tọa độ tâm bắn (vị trí Boss)
        --   48            : Số tia đạn (count) – càng nhiều càng khó né
        --   250           : Tốc độ bay (pixel/giây) – chậm, cho người chơi thời gian phản ứng
        --   radius = 6    : Viên đạn cỡ vừa (pixel), dễ nhìn thấy
        --   color = {1, 0.5, 0.8}: Màu hồng nhạt (R=100%, G=50%, B=80%) – thẩm mỹ Danmaku
        self:scheduleBurst(0.0, function()
            BulletPatterns.circleBurst(bManager, self.x, self.y, 48, 250, {radius = 6, color = {1, 0.5, 0.8}})
        end)
        self:scheduleBurst(1.0, function()
            BulletPatterns.circleBurst(bManager, self.x, self.y, 48, 250, {radius = 6, color = {1, 0.5, 0.8}})
        end)
        self:scheduleBurst(1.5, function()
            BulletPatterns.circleBurst(bManager, self.x, self.y, 48, 250, {radius = 6, color = {1, 0.5, 0.8}})
        end)
    -- Trong castAttack, chiêu 2 dùng scheduleBurst:
    elseif idx == 2 then

        -- Loạt 1: bắn ngay sau 0s (vẫn có delay cảnh báo 1.0s bên trong đạn)
        self:scheduleBurst(0.0, function()
            BulletPatterns.cone(bManager, self.x, self.y, player.x, player.y, 5, math.pi/4, 0,
                {shape = "needle", color = {0.8, 1, 0.2}, delay = 1.0, acceleration = 800, maxSpeed = 1000})
        end)

        -- Loạt 2: bắn sau 0.6s
        self:scheduleBurst(2.0, function()
            BulletPatterns.cone(bManager, self.x, self.y, player.x, player.y, 5, math.pi/4, 0,
                {shape = "needle", color = {0.8, 1, 0.2}, delay = 1.0, acceleration = 800, maxSpeed = 1000})
        end)

        -- Loạt 3: bắn sau 1.2s
        self:scheduleBurst(4.0, function()
            BulletPatterns.cone(bManager, self.x, self.y, player.x, player.y, 5, math.pi/4, 0,
                {shape = "needle", color = {0.8, 1, 0.2}, delay = 1.0, acceleration = 800, maxSpeed = 1000})
        end)
            
    elseif idx == 3 then
        -- 3. Boomerang Crescent: Bắn 2 tia gọng kìm nảy tường
        BulletPatterns.bouncingSpread(
            bManager,           -- manager: Trình quản lý đạn
            self.x, self.y,     -- x, y: Tọa độ xuất phát (Boss)
            player.x, player.y, -- targetX, targetY: Tọa độ nhắm tới (Player)
            10,                  -- count: Số lượng đạn (Bắn 2 tia)
            math.pi / 2,        -- spreadAngle: Góc xòe giữa 2 viên đạn (math.pi/2 = 90 độ)
            350,                -- speed: Tốc độ đạn bay
            {
                radius = 8, 
                color = {1, 1, 0}, -- Đạn màu vàng (Boomerang Crescent)
                bounceCount = 5,     -- Đạn nảy tối đa 5 lần trước khi biến mất
                lifetime = 10.0     -- Thời gian sống 10 giây
            }
        )
    elseif idx == 4 then
        -- ============================================================
        -- CHIÊU 4: BOUNCING STAR – Sao băng dội tường
        -- ============================================================
        -- Bắn 8 viên đạn hình ngôi sao theo hướng NGẪU NHIÊN (scatter),
        -- mỗi viên nảy lại 1 lần khi chạm tường rồi mới biến mất.
        -- Chiêu này tạo ra sự hỗn loạn khó đoán vì đạn bay không theo
        -- quy luật cố định, buộc người chơi phải phản xạ liên tục.
        --
        -- Cơ chế scatter (rải rác ngẫu nhiên):
        --   Mỗi viên đạn được gán một góc ngẫu nhiên, thường thiên về
        --   hướng lên trên (để đạn không bay thẳng vào tường ngay lập tức).
        --   Góc được tính nội bộ bởi BulletPatterns.scatter.
        --
        -- Tham số:
        --   bManager        : Trình quản lý đạn
        --   self.x, self.y  : Tọa độ Boss (điểm xuất phát đạn)
        --   16              : Số viên đạn bắn ra (count)
        --   200             : Tốc độ tối thiểu (pixel/giây) – đạn chậm nhất
        --   350             : Tốc độ tối đa (pixel/giây) – đạn nhanh nhất
        --                     → Mỗi viên nhận tốc độ ngẫu nhiên trong [200, 350]
        --                     → Tạo cảm giác "bắn tung tóe" tự nhiên
        --   type = "star"   : Vẽ hình ngôi sao thay vì hình tròn
        --   color = {1,0.8,0}: Màu vàng cam (R=100%, G=80%, B=0%) – gợi lên hình ảnh sao băng
        --   bounceCount = 1 : Mỗi viên chỉ được nảy đúng 1 lần rồi biến mất
        --                     → Sau khi nảy, hướng bay thay đổi bất ngờ tăng độ khó
        BulletPatterns.scatter(bManager, self.x, self.y, 16, 200, 350, {type = "star", color = {1, 0.8, 0}, bounceCount = 5})
        
    elseif idx == 5 then
        -- ============================================================
        -- CHIÊU 5: PULSING RING – Vòng rào cản xung điện
        -- ============================================================
        -- Bắn 12 viên đạn cỡ LỚN tỏa đều 360° giống Petal Orb (chiêu 1),
        -- nhưng ít tia hơn (12 thay vì 48) và viên đạn TO HƠN NHIỀU (radius 25 vs 6).
        --
        -- Sự khác biệt then chốt so với chiêu 1:
        --   • Chỉ có 12 tia → kẽ hở giữa các viên RỘNG hơn, tưởng dễ né hơn...
        --   • Nhưng mỗi viên to gấp 2.5 lần (radius 25 vs 6) → thực ra khó né hơn!
        --   • Tốc độ chậm hơn (120 vs 150) → đạn "trôi" chậm, bịt góc lâu hơn.
        --
        -- Công thức góc: mỗi viên cách nhau 360°/12 = 30°
        -- (Tính nội bộ bởi circleBurst: angleStep = 2π / 121`
        --
        -- Tham số:
        --   bManager        : Trình quản lý đạn
        --   self.x, self.y  : Tọa độ Boss (tâm vòng đạn)
        --   12               : Số tia (count) – ít tia, nhưng mỗi tia rất to
        --   120             : Tốc độ bay (pixel/giây) – chậm, đạn "lơ lửng" lâu trên màn hình
        --   radius = 25     : Viên đạn rất lớn – đóng vai trò như "rào cản" di động
        --   color = {0,1,1} : Màu xanh ngọc (R=0%, G=100%, B=100%) – nổi bật, dễ phân biệt với các chiêu khác
        BulletPatterns.circleBurst(bManager, self.x, self.y, 12, 120, {radius = 25, color = {0, 1, 1}})
        
    elseif idx == 6 then
        -- ============================================================
        -- CHIÊU 6: TRACKING WISP – Mưa đom đóm truy đuổi
        -- ============================================================
        -- Tạo ra 10 viên đạn rơi từ trên xuống (mưa đạn) trải đều theo
        -- chiều ngang màn hình. Điểm đặc biệt: trong 2 giây đầu, mỗi viên
        -- TỰ ĐỘNG XOAY hướng về phía player (homing), sau đó bay thẳng.
        --
        -- Cơ chế homing (truy đuổi) hoạt động như sau:
        --   Mỗi frame, đạn tính góc từ vị trí nó đến vị trí player,
        --   rồi xoay góc bay hiện tại về phía đó với lực homingPower.
        --   Công thức gần đúng: angle += homingPower * dt * sign(angleDiff)
        --   → homingPower = 1.5 rad/s → xoay tối đa 1.5 radian (~86°) mỗi giây,
        --     đủ mạnh để "bám" player nhưng không teleport ngay vào người.
        --
        -- Sau homingDuration = 2.0 giây, đạn tắt chế độ truy đuổi và
        -- tiếp tục bay thẳng theo hướng cuối cùng nó đang hướng tới.
        -- → Người chơi phải đổi hướng liên tục để tránh bị "khóa".
        --
        -- Tham số:
        --   bManager              : Trình quản lý đạn
        --   0, 0                  : Tọa độ góc trên-trái của vùng spawn mưa đạn (x_start, y_start)
        --   love.graphics.getWidth(): Chiều rộng màn hình – mưa trải đều toàn bộ chiều ngang
        --   10                    : Số viên đạn (count)
        --   100                   : Tốc độ rơi (pixel/giây) – rơi chậm để homing có thời gian xoay
        --   isHoming = true       : Bật chế độ tự truy đuổi player
        --   target = player       : Đối tượng bị truy đuổi (truyền thẳng object player vào)
        --   homingPower = 1.5     : Tốc độ xoay hướng (radian/giây) – càng cao càng "thông minh"
        --   homingDuration = 2.0  : Thời gian truy đuổi (giây) – sau đó bay thẳng
        --   color = {0.3,0.1,0.9} : Màu tím đậm (R=30%, G=10%, B=90%) – gợi hình ảnh đom đóm ma quái
        BulletPatterns.rain(bManager, 0, 0, love.graphics.getWidth(), 10, 100, 
            {isHoming = true, target = player, homingPower = 1.5, homingDuration = 2.0, color = {0.3, 0.1, 0.9}})
    end
end

function DemonKing:executePhase2Attacks(bManager, player)
    local idx = self.currentAttackIndex
    
    -- Ở Phase 2 (The Illusion), Boss bắt đầu dùng Laser và các đòn cắt góc
    if idx == 1 or idx == 4 then
        -- Laser Lotus: Quét ngang màn hình
        BulletPatterns.spawnLaser(bManager, self, 0, 0, math.pi, {width = 40, telegraph = 1.0, duration = 2.5, sweepSpeed = -1.2, color = {1, 0.2, 0.5}})
    elseif idx == 3 or idx == 6 then
        -- Giant Vertical Laser: Bắn từ trên xuống, chiếm diện rộng
        BulletPatterns.giantVerticalLaser(bManager, { telegraph = 1.5, duration = 1.0, color = {0.9, 0.1, 0.1} })
    else
        -- Nhịp 2 và 5: Tỏa vòng tròn đạn
        BulletPatterns.circleBurst(bManager, self.x, self.y, 24, 200, {radius = 4, color = {0.5, 0, 1}})
    end
end

function DemonKing:executePhase3Attacks(bManager, player)
    -- Ở Phase 3 (Absolute Despair), tốc độ đánh là 0.8s, tạo ra ma trận đạn thật sự
    -- print(string.format("[DemonKing] Phase 3 Attack! AtkIdx=%d HP=%d", self.currentAttackIndex, self.hp))
    
    BulletPatterns.circleBurst(bManager, self.x, self.y, 36, 300, {radius = 3, color = {1, 0, 0}})
    BulletPatterns.cone(bManager, self.x, self.y, player.x, player.y, 5, math.pi/2, 400, {radius = 5, color = {0, 0, 0}})
    
    -- Cứ mỗi 3 nhịp đạn bay sẽ có một vệt Laser khổng lồ nhắm thẳng vào player
    if self.currentAttackIndex % 3 == 0 then
        -- print("[DemonKing] PHASE 3 SPECIAL: Death Lock Ray!")
        -- Death Lock Ray
        BulletPatterns.spawnLaser(bManager, self, 0, 0, math.atan2(player.y - self.y, player.x - self.x), {width = 100, telegraph = 1.5, duration = 0.5, color = {1, 0, 0}})
    end
end

function DemonKing:draw()
    -- Vẽ ngoại hình Boss
    if self.flashTimer and self.flashTimer > 0 then
        if FlashEffect then FlashEffect:apply(1.0, {1, 1, 1}) end
    end
    
    love.graphics.setColor(0.8, 0.1, 0.1)
    love.graphics.rectangle("fill", self.x - 30, self.y - 30, 60, 60)
    love.graphics.setColor(1, 1, 1)
    
    if self.flashTimer and self.flashTimer > 0 then
        if FlashEffect then FlashEffect:unapply() end
    end
end

return DemonKing