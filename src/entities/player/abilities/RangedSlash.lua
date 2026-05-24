-- src/entities/player/abilities/RangedSlash.lua
-- ============================================================
--  RangedSlash — Kỹ năng bắn sóng kiếm tầm xa của Player
--
--  Ý tưởng tổng thể:
--    Khi người chơi dùng kỹ năng này, một "viên đạn sóng kiếm"
--    (projectile) sẽ được tạo ra và bay theo hướng chuột.
--    Đạn sẽ gây sát thương cho kẻ địch hoặc boss nếu va chạm,
--    rồi tự hủy sau một khoảng thời gian hoặc khi ra khỏi màn hình.
-- ============================================================

-- Nạp thư viện class để hỗ trợ lập trình hướng đối tượng (OOP) trong Lua.
-- Lua không có class sẵn như Python/Java, nên cần dùng thư viện bên ngoài.
local class     = require 'libs.middleclass.middleclass'

-- Nạp module kiểm tra va chạm (Collision Detection).
-- Dùng để xác định xem đạn có chạm vào kẻ địch không.
local Collision = require 'src.utils.math.Collision'

-- Nạp module easing — dùng để tạo hiệu ứng thay đổi mượt mà theo thời gian.
-- Ví dụ: đạn mờ dần khi sắp hết vòng đời thay vì biến mất đột ngột.
local Easing    = require 'src.utils.math.Easing'

-- Tạo class RangedSlash bằng thư viện middleclass.
-- Class này đại diện cho toàn bộ kỹ năng sóng kiếm tầm xa của player.
local RangedSlash = class('RangedSlash')

-- ============================================================
--  HÀM NỘI BỘ: newProjectile
--  Mục đích: Tạo ra một "viên đạn sóng kiếm" mới dưới dạng bảng Lua (table).
--
--  Tham số:
--    x, y   — Vị trí xuất phát của đạn (thường là vị trí của player)
--    angle  — Góc bay (radian), tính từ player đến con trỏ chuột
--    cfg    — Bảng cấu hình, chứa các thông số như tốc độ, sát thương,...
--
--  Trả về: một table chứa toàn bộ trạng thái của viên đạn
-- ============================================================
local function newProjectile(x, y, angle, cfg)
    -- Tốc độ bay của đạn, mặc định 520 pixel/giây nếu không có cấu hình.
    local speed = cfg.speed or 520

    return {
        -- Vị trí hiện tại của đạn trên màn hình.
        x          = x,
        y          = y,

        -- Vận tốc theo hai chiều X và Y.
        -- Dùng cos/sin để phân tích góc angle thành vectơ 2D.
        -- Ví dụ: angle = 0 (hướng phải) → vx = speed, vy = 0
        vx         = math.cos(angle) * speed,
        vy         = math.sin(angle) * speed,

        -- Kích thước hộp va chạm (hitbox) của đạn.
        -- Rộng hơn chiều cao vì sóng kiếm thường có dạng elip nằm ngang.
        width      = cfg.width or 48,
        height     = cfg.height or 14,

        -- Góc xoay khi vẽ đạn — giữ nguyên theo hướng bay để trông tự nhiên.
        angle      = angle,

        -- Sát thương gây ra cho mục tiêu khi trúng đạn.
        damage     = cfg.damage or 22,

        -- Nếu pierce = true, đạn xuyên qua kẻ địch thay vì bị hủy sau khi trúng.
        pierce     = cfg.pierce or false,

        -- Thời gian sống tối đa của đạn (giây). Sau thời gian này, đạn tự hủy.
        lifetime   = cfg.lifetime or 0.55,

        -- Bộ đếm tuổi thọ — tăng dần theo thời gian thực.
        -- Khi _age >= lifetime thì đạn bị xóa.
        _age       = 0,

        -- Màu sắc của đạn theo định dạng {R, G, B} từ 0.0 đến 1.0.
        -- Màu mặc định: xanh lam-cyan nhạt.
        color      = cfg.color or { 0.4, 0.9, 1.0 },

        -- Bán kính phát sáng (glow effect) xung quanh đạn, tính bằng pixel.
        glowRadius = cfg.glowRadius or 8,

        -- Trạng thái sống/chết của đạn.
        -- Khi isAlive = false, đạn sẽ bị xóa khỏi danh sách ở vòng update tiếp theo.
        isAlive    = true,

        -- Danh sách các entity đã bị đạn này va chạm.
        -- Dùng table thay vì array để tra cứu nhanh (O(1)) theo key là object.
        -- Mục đích: tránh việc một viên đạn gây sát thương 2 lần cho cùng một mục tiêu
        -- trong một frame (đặc biệt quan trọng khi pierce = true).
        _hitList   = {},
    }
end

-- ============================================================
--  KHỞI TẠO (Constructor)
--  Gọi một lần duy nhất khi tạo instance RangedSlash.
--
--  player    — Tham chiếu đến đối tượng player để truy cập vị trí,
--              combatManager, và các ability khác (như melee).
--  skillData — Bảng dữ liệu cấu hình kỹ năng (đọc từ file data/skills).
-- ============================================================
function RangedSlash:initialize(player, skillData)
    self.player      = player      -- Lưu tham chiếu player để dùng trong update/draw
    self.skillData   = skillData   -- Lưu cấu hình kỹ năng (tốc độ, sát thương, v.v.)
    self.projectiles = {}          -- Danh sách đạn đang hoạt động trên màn hình
    self.cooldown    = 0           -- Thời gian hồi chiêu còn lại (giây), bắt đầu là 0 (sẵn sàng)
end

-- ============================================================
--  CẬP NHẬT MỖI FRAME (Update Loop)
--  Gọi mỗi frame bởi hệ thống game chính.
--
--  dt — Delta time: thời gian trôi qua kể từ frame trước (giây).
--       Nhân với dt đảm bảo chuyển động mượt mà và không phụ thuộc
--       vào FPS (60fps hay 30fps đều di chuyển như nhau).
-- ============================================================
function RangedSlash:update(dt)
    -- === PHẦN 1: ĐẾM NGƯỢC THỜI GIAN HỒI CHIÊU ===
    -- Giảm cooldown theo thời gian thực. math.max đảm bảo không xuống dưới 0.
    -- Nếu không có điều kiện này, cooldown có thể thành số âm, gây lỗi logic.
    if self.cooldown > 0 then
        self.cooldown = math.max(0, self.cooldown - dt)
    end

    -- Lấy tham chiếu cục bộ để code ngắn gọn hơn và truy cập nhanh hơn.
    local player = self.player
    local cm     = player.combatManager  -- CombatManager chứa danh sách kẻ địch, boss
    local W      = love.graphics.getWidth()   -- Chiều rộng màn hình (pixel)
    local H      = love.graphics.getHeight()  -- Chiều cao màn hình (pixel)

    -- === PHẦN 2: CẬP NHẬT TỪNG VIÊN ĐẠN ===
    -- Duyệt ngược từ cuối về đầu (#self.projectiles → 1) vì ta có thể xóa
    -- phần tử trong vòng lặp. Nếu duyệt xuôi và xóa phần tử, các chỉ số
    -- phía sau bị lệch, dẫn đến bỏ sót hoặc truy cập sai phần tử.
    for i = #self.projectiles, 1, -1 do
        local p = self.projectiles[i]

        -- Nếu đạn đã chết (từ frame trước), xóa khỏi danh sách và bỏ qua.
        if not p.isAlive then
            table.remove(self.projectiles, i)
        else
            -- === DI CHUYỂN ĐẠN ===
            -- Cập nhật vị trí theo vận tốc nhân với delta time.
            -- Công thức vật lý cơ bản: vị_trí_mới = vị_trí_cũ + vận_tốc × thời_gian
            p.x    = p.x + p.vx * dt
            p.y    = p.y + p.vy * dt

            -- Tăng tuổi thọ của đạn lên theo thời gian thực.
            p._age = p._age + dt

            -- === KIỂM TRA ĐẠN CÓ CẦN HỦY KHÔNG ===
            -- Hủy nếu hết tuổi thọ HOẶC bay ra ngoài màn hình (với lề 50px).
            -- Lề 50px tránh trường hợp đạn nhìn thấy nhưng chưa bị hủy ở sát rìa màn hình.
            if p._age >= p.lifetime
            or p.x < -50 or p.x > W + 50
            or p.y < -50 or p.y > H + 50 then
                p.isAlive = false

            else
                -- === KIỂM TRA VA CHẠM VỚI KẺ ĐỊCH ===
                -- Chỉ kiểm tra nếu combatManager tồn tại (tránh lỗi nil).
                if cm then
                    -- Gộp tất cả mục tiêu (enemies + boss) vào một danh sách chung.
                    -- Cách này giúp đoạn code va chạm phía dưới không cần phân biệt
                    -- là enemy hay boss — xử lý thống nhất cho cả hai.
                    local allTargets = {}
                    if cm.enemies then
                        for _, e in ipairs(cm.enemies) do table.insert(allTargets, e) end
                    end
                    -- Chỉ thêm boss nếu boss tồn tại VÀ chưa chết.
                    if cm.boss and not cm.boss.isDead then
                        table.insert(allTargets, cm.boss)
                    end

                    -- Kiểm tra từng mục tiêu xem đạn có chạm không.
                    for _, target in ipairs(allTargets) do
                        -- Bỏ qua mục tiêu bị vô hiệu hóa hoặc đã chết.
                        -- isActive ~= false: chấp nhận cả nil (chưa có field này) lẫn true.
                        if target.isActive ~= false and not target.isDead then

                            -- Bỏ qua nếu mục tiêu này đã bị viên đạn này hit rồi.
                            -- Quan trọng với đạn pierce để không gây double damage.
                            if not p._hitList[target] then

                                -- Lấy bán kính hitbox của mục tiêu.
                                -- Ưu tiên hitboxRadius, nếu không có thì dùng radius, cuối cùng mặc định 20.
                                local tr = target.hitboxRadius or target.radius or 20

                                -- Kiểm tra va chạm giữa hình tròn (target) và hình chữ nhật xoay (đạn).
                                -- Dùng AABB (Axis-Aligned Bounding Box) của đạn.
                                -- p.x - p.width*0.5: góc trên-trái của AABB (vì p.x là tâm đạn).
                                if Collision.circleAabb(
                                    target.x, target.y, tr,          -- Tâm và bán kính của target
                                    p.x - p.width * 0.5,             -- Góc trái AABB của đạn
                                    p.y - p.height * 0.5,            -- Góc trên AABB của đạn
                                    p.width, p.height)               -- Kích thước AABB của đạn
                                then
                                    -- VA CHẠM XẢY RA: gây sát thương cho mục tiêu.
                                    -- Truyền thêm metadata (source, attacker) để target
                                    -- có thể phản ứng khác nhau tuỳ nguồn damage (ví dụ: hiệu ứng, log).
                                    target:takeDamage(p.damage, { source = "ranged", attacker = player })

                                    -- Đánh dấu target này vào hitList để không bị hit lần 2.
                                    p._hitList[target] = true

                                    -- Nếu đạn KHÔNG xuyên: hủy đạn ngay, dừng kiểm tra các target còn lại.
                                    -- break thoát khỏi vòng for, tiết kiệm CPU không cần check thêm.
                                    if not p.pierce then
                                        p.isAlive = false
                                        break
                                    end
                                    -- Nếu pierce = true: không hủy, tiếp tục vòng lặp để hit target tiếp theo.
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- ============================================================
--  THỬ BẮN MỘT VIÊN ĐẠN (tryAttack)
--  Gọi từ bên ngoài (thường từ hệ thống input/combat) để kích hoạt kỹ năng.
--
--  angle — Góc hướng bắn (radian), thường được tính là:
--          math.atan2(mouseY - player.y, mouseX - player.x)
--
--  Trả về: true nếu bắn thành công, false nếu đang hồi chiêu.
-- ============================================================
function RangedSlash:tryAttack(angle)
    -- Từ chối bắn nếu kỹ năng đang hồi chiêu.
    if self.cooldown > 0 then return false end

    -- Lấy cấu hình từ skillData (tránh hardcode, dễ chỉnh từ file data).
    local cfg     = self.skillData.ranged.slash_wave
    local projCfg = cfg.projectile  -- Cấu hình riêng cho viên đạn

    -- Tạo viên đạn mới tại vị trí player, hướng theo angle.
    local p = newProjectile(self.player.x, self.player.y, angle, projCfg)

    -- Thêm đạn vào danh sách đang hoạt động để update và draw mỗi frame.
    table.insert(self.projectiles, p)

    -- Kích hoạt thời gian hồi chiêu để ngăn bắn liên tiếp quá nhanh.
    -- Đọc từ config để dễ cân bằng gameplay mà không sửa code.
    self.cooldown = cfg.fire.cooldown or 0.55

    -- === HIỆU ỨNG ANIMATION KÈM THEO ===
    -- Kích hoạt swing animation nhẹ (giống chém kiếm nhưng rút gọn)
    -- để tạo cảm giác "player đang tạo ra làn sóng kiếm".
    -- Nếu không có animation này, kỹ năng trông rất trơ và thiếu phản hồi thị giác.
    self.player.abilities.melee:_startSwingAnim(angle, {
        duration   = 0.12,                          -- Thời gian animation (ngắn vì chỉ là hiệu ứng phụ)
        startAngle = -0.4,                          -- Góc bắt đầu vung (radian)
        endAngle   = 0.4,                           -- Góc kết thúc vung (radian)
        easing     = "linear",                      -- Kiểu easing — linear vì animation ngắn, mượt đủ dùng
        arcColor   = projCfg.color or { 0.4, 0.9, 1.0 }, -- Màu cung vung khớp với màu đạn để nhất quán
        arcAlpha   = 0.35,                          -- Độ trong suốt vừa phải (không quá chói)
        lineWidth  = 1.5,                           -- Độ dày nét vẽ cung
    })

    return true
end

-- ============================================================
--  VẼ TẤT CẢ ĐẠN ĐANG HOẠT ĐỘNG (Draw)
--  Gọi mỗi frame sau khi update, trong giai đoạn render.
--
--  Mỗi đạn được vẽ 3 lớp chồng lên nhau để tạo hiệu ứng phát sáng:
--    1. Glow (hào quang mờ bên ngoài)
--    2. Core (thân đạn chính)
--    3. Highlight (điểm sáng nhỏ phía trước, tạo cảm giác 3D/khối)
-- ============================================================
function RangedSlash:draw()
    for _, p in ipairs(self.projectiles) do
        if p.isAlive then
            -- Tính tỉ lệ tuổi thọ đã qua (0.0 = vừa sinh, 1.0 = sắp chết).
            -- Dùng để làm đạn mờ dần theo thời gian (fade out).
            local ageRatio = p._age / p.lifetime

            -- Tính alpha (độ mờ/đục) theo tỉ lệ tuổi, dùng easing sineOut để
            -- hiệu ứng mờ trông tự nhiên (giảm nhanh lúc đầu, chậm dần).
            -- map(ageRatio, 1.0, 0.3, ...) → alpha bắt đầu từ 1.0, kết thúc ở 0.3.
            local alpha    = Easing.map(ageRatio, 1.0, 0.3, Easing.sineOut)
            local c        = p.color  -- Màu đạn shorthand cho gọn

            -- Lưu trạng thái transform hiện tại trước khi dịch/xoay.
            -- Cần thiết vì LÖVE dùng ma trận transform toàn cục — nếu không
            -- push/pop, mọi đối tượng vẽ sau sẽ bị ảnh hưởng bởi transform này.
            love.graphics.push()

            -- Dịch gốc tọa độ về vị trí trung tâm của đạn.
            -- Sau bước này, tọa độ (0, 0) = tâm đạn.
            love.graphics.translate(p.x, p.y)

            -- Xoay canvas theo hướng bay của đạn.
            -- Làm đạn luôn hướng mũi về phía trước, không bao giờ vẽ "ngang".
            love.graphics.rotate(p.angle)

            -- === LỚP 1: GLOW (hào quang mờ) ===
            -- Alpha nhân 0.3 để glow rất mờ, chỉ gợi ý ánh sáng.
            -- Kích thước lớn hơn core một chút (+ glowRadius) để tràn ra ngoài.
            love.graphics.setColor(c[1], c[2], c[3], alpha * 0.3)
            love.graphics.ellipse("fill", 0, 0,
                p.width * 0.5 + p.glowRadius,         -- Bán trục X
                p.height * 0.5 + p.glowRadius * 0.4)  -- Bán trục Y (nhỏ hơn để glow dẹt theo hình đạn)

            -- === LỚP 2: CORE (thân đạn chính) ===
            -- Alpha nguyên, màu đầy đủ — đây là phần rõ nhất.
            love.graphics.setColor(c[1], c[2], c[3], alpha)
            love.graphics.ellipse("fill", 0, 0, p.width * 0.5, p.height * 0.5)

            -- === LỚP 3: HIGHLIGHT (điểm sáng phía trước) ===
            -- Màu trắng, alpha nhân 0.5 để chỉ gợi ý, không quá chói.
            -- Lệch về phía trên-trước (-x, -y) để giả lập ánh sáng từ trên chiếu xuống.
            -- Kích thước bằng 1/4 core để chỉ là một điểm sáng nhỏ.
            love.graphics.setColor(1, 1, 1, alpha * 0.5)
            love.graphics.ellipse("fill",
                -p.width * 0.1,   -- Lệch sang trái (phía trước đạn khi xoay)
                -p.height * 0.1,  -- Lệch lên trên
                p.width * 0.25,   -- Bán trục X nhỏ hơn core
                p.height * 0.25)  -- Bán trục Y nhỏ hơn core

            -- Khôi phục lại trạng thái transform trước khi vẽ đạn này.
            love.graphics.pop()
        end
    end

    -- Reset màu về trắng đục (1,1,1,1) sau khi vẽ xong TẤT CẢ đạn.
    -- Quan trọng! Nếu không reset, mọi thứ được vẽ sau (UI, player, v.v.)
    -- sẽ bị tô màu theo màu cuối cùng đã setColor.
    love.graphics.setColor(1, 1, 1, 1)
end

-- ============================================================
--  RESET KỸ NĂNG
--  Gọi khi cần xóa sạch trạng thái: khi player chết, đổi màn,
--  hoặc khi bắt đầu lại game.
--  Không reset skillData vì đó là cấu hình tĩnh, không thay đổi.
-- ============================================================
function RangedSlash:reset()
    self.projectiles = {}  -- Xóa tất cả đạn đang bay
    self.cooldown    = 0   -- Cho phép dùng kỹ năng ngay lập tức sau reset
end

return RangedSlash