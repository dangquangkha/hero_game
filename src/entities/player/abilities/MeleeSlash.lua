-- src/entities/player/abilities/MeleeSlash.lua
-- ============================================================
--  MeleeSlash — Kỹ năng cận chiến và combo của Player
--
--  Ý tưởng tổng thể:
--    Đây là kỹ năng đánh tay đôi (melee) của player. Nó hỗ trợ:
--      1. Đòn chém thường (Hit 1) — có cooldown, có animation cung kiếm
--      2. Hệ thống combo — nếu người chơi nhấn đúng lúc, các đòn tiếp theo
--         có sát thương/hiệu ứng khác nhau (Hit 2, Hit 3,...)
--      3. Chế độ tập trung (Focus) — thay đổi tầm đánh, sát thương, animation
--      4. Hiệu ứng va chạm: flash màn hình, hit-stop (đóng băng tạm thời)
-- ============================================================

-- Thư viện OOP để tạo class trong Lua (Lua không có sẵn class).
local class        = require 'libs.middleclass.middleclass'
local Collision    = require 'src.utils.math.Collision'
local Easing       = require 'src.utils.math.Easing'
local ComboTracker = require 'src.systems.combat.ComboTracker'
local AudioManager = require 'src.systems.AudioManager'

-- Module easing — dùng cho animation mượt (swing arc, flash fade,...).
local Easing       = require 'src.utils.math.Easing'

-- Module theo dõi trạng thái combo — biết player đang ở hit thứ mấy,
-- còn bao nhiêu thời gian để tiếp tục combo, v.v.
local ComboTracker = require 'src.systems.combat.ComboTracker'

local MeleeSlash = class('MeleeSlash')

-- ============================================================
--  KHỞI TẠO (Constructor)
--  Gọi một lần khi tạo instance. Thiết lập toàn bộ trạng thái ban đầu.
-- ============================================================
function MeleeSlash:initialize(player, skillData)
    self.player     = player      -- Tham chiếu tới player để truy cập vị trí, combatManager, v.v.
    self.skillData  = skillData   -- Bảng cấu hình kỹ năng (đọc từ file data, không hardcode)

    -- === COOLDOWN & ANIMATION STATE ===
    -- Tất cả các biến dưới đây mô tả trạng thái của animation "cung kiếm" (swing arc).
    -- Tách riêng từng biến thay vì dùng một table để truy cập nhanh hơn mỗi frame.

    self.cooldown             = 0          -- Thời gian hồi chiêu còn lại (giây)
    self.swingActive          = false      -- Swing animation có đang chạy không?
    self.swingTimer           = 0          -- Thời gian đã trôi qua của animation hiện tại
    self.swingDuration        = 0          -- Tổng thời gian của animation (giây)
    self.swingStartAngle      = 0          -- Góc bắt đầu của cung kiếm (radian, tương đối với attackAngle)
    self.swingEndAngle        = 0          -- Góc kết thúc của cung kiếm (radian, tương đối với attackAngle)
    self.swingEasingFn        = nil        -- Hàm easing để animation trông tự nhiên (quadOut, sineIn,...)
    self.swingArcColor        = { 0.4, 0.9, 1.0 }  -- Màu cung kiếm (xanh cyan mặc định)
    self.swingArcAlpha        = 0.55       -- Độ trong suốt của cung kiếm
    self.swingLineWidth       = 2.5        -- Độ dày nét vẽ cung kiếm (pixel)
    self.attackAngle          = 0          -- Hướng tấn công hiện tại (radian, từ player đến chuột)
    self.currentSwingDuration = 0          -- Bản sao duration để tính progress ở nơi khác dùng

    -- === COMBO TRACKER ===
    -- Tạo một instance ComboTracker riêng cho kỹ năng này.
    -- ComboTracker theo dõi: player đang ở hit thứ mấy, cửa sổ combo còn bao lâu.
    -- Truyền skillData vào để nó biết tối đa bao nhiêu hit, window mỗi hit bao lâu.
    self.comboTracker = ComboTracker(skillData)

    -- === HIỆU ỨNG VA CHẠM (IMPACT EFFECTS) ===
    -- impactFlashTimer/Duration: điều khiển hiệu ứng chớp sáng trắng khi trúng đòn.
    -- hitStopTimer: "đóng băng" vật lý một vài frame khi trúng đòn mạnh —
    --   đây là kỹ thuật game feel cổ điển, tạo cảm giác đòn đánh "nặng" hơn.
    self.impactFlashTimer    = 0
    self.impactFlashDuration = 0
    self.hitStopTimer        = 0
end

-- ============================================================
--  CẬP NHẬT MỖI FRAME
--  Xử lý: đếm ngược cooldown, cập nhật combo, tiến animation swing,
--         đếm ngược flash và hit-stop.
-- ============================================================
function MeleeSlash:update(dt)
    -- Đếm ngược cooldown, không để xuống âm.
    if self.cooldown > 0 then
        self.cooldown = math.max(0, self.cooldown - dt)
    end

    -- Cho ComboTracker tự đếm ngược cửa sổ thời gian combo.
    -- Nếu player không nhấn kịp trong window, combo sẽ bị reset bên trong tracker.
    self.comboTracker:update(dt)

    -- Tiến animation swing arc theo thời gian.
    -- Khi swingTimer vượt swingDuration, dừng animation (không loop).
    -- Clamp timer ở swingDuration để tỉ lệ progress luôn đúng là 1.0 lúc kết thúc.
    if self.swingActive then
        self.swingTimer = self.swingTimer + dt
        if self.swingTimer >= self.swingDuration then
            self.swingActive = false
            self.swingTimer  = self.swingDuration  -- Clamp, tránh overshoot
        end
    end

    -- Đếm ngược hiệu ứng chớp sáng sau khi trúng đòn.
    if self.impactFlashTimer > 0 then
        self.impactFlashTimer = math.max(0, self.impactFlashTimer - dt)
    end

    -- Đếm ngược hit-stop (trạng thái "đóng băng" ngắn tạo cảm giác đòn nặng).
    -- Hệ thống khác (physics, AI) có thể đọc hitStopTimer > 0 để tạm dừng.
    if self.hitStopTimer > 0 then
        self.hitStopTimer = math.max(0, self.hitStopTimer - dt)
    end
end

-- ============================================================
--  THỬ TẤN CÔNG CẬN CHIẾN (tryAttack)
--  Điểm vào duy nhất từ bên ngoài để kích hoạt tấn công melee.
--
--  angle   — Góc từ player đến chuột (radian)
--  scaling — Bảng thông số được tính dựa trên Power Level hiện tại của player
--            (damageMult, rangeMult, cooldown, comboEnabled,...)
--
--  Logic ưu tiên:
--    1. Nếu combo đang mở VÀ được bật → thực hiện đòn combo tiếp theo
--    2. Nếu không cooldown → đòn thường (Hit 1)
--    3. Nếu đang cooldown → từ chối tấn công
-- ============================================================
function MeleeSlash:tryAttack(angle, scaling)
    -- Kiểm tra điều kiện combo: tính năng có bật không và tracker có cho phép không.
    -- canCombo() trả về true nếu player đã đánh ít nhất 1 hit và vẫn trong cửa sổ combo.
    local canCombo = scaling.comboEnabled and self.comboTracker:canCombo()
    if canCombo then
        return self:_doComboHit(scaling)
    end

    -- Không combo → kiểm tra cooldown thường.
    if self.cooldown > 0 then return false end

    -- Lấy danh sách mục tiêu nằm trong vùng tấn công (arc hitbox).
    local targets = self:_getMeleeTargets(angle, scaling)

    -- Thực hiện đòn chém và áp dụng damage, animation, hiệu ứng.
    return self:_doMeleeAttack(angle, scaling, targets)
end

-- ============================================================
--  LẤY DANH SÁCH MỤC TIÊU TRONG VÙNG ĐÁNH (_getMeleeTargets)
--  Tính toán tầm đánh và góc cung, sau đó hỏi Collision module
--  để lọc ra các entity nằm trong vùng đó.
--
--  Nếu player đang Focus: tầm đánh ngắn hơn nhưng góc hẹp hơn (chính xác hơn).
-- ============================================================
function MeleeSlash:_getMeleeTargets(angle, scaling)
    local player  = self.player
    local base    = self.skillData.melee.base       -- Cấu hình cơ bản của đòn chém
    local focus   = base.focus_modifier             -- Modifier khi player đang Focus

    -- Tính tầm đánh theo scaling của Power Level.
    local range   = base.hitbox.range * (scaling.rangeMult or 1.0)

    -- Nửa góc cung (arcHalfRad): 0.785 rad ≈ 45° → tổng cung = 90°.
    local arcHalf = base.hitbox.arcHalfRad

    -- Nếu đang Focus, áp dụng modifier (tầm ngắn hơn, góc hẹp hơn).
    if player.isFocused then
        range   = range   * (focus.rangeMult or 0.75)
        arcHalf = focus.arcHalfRad or arcHalf
    end

    -- Gộp enemies và boss vào một danh sách để truyền vào hàm va chạm.
    local cm      = player.combatManager
    local targets = {}
    if cm then
        if cm.enemies then
            for _, e in ipairs(cm.enemies) do table.insert(targets, e) end
        end
        if cm.boss and not cm.boss.isDead then
            table.insert(targets, cm.boss)
        end
    end

    -- Gọi Collision.meleeTargets để lọc ra các entity thực sự nằm trong cung.
    -- Trả về danh sách { entity, distSq } đã được lọc và sắp xếp theo khoảng cách.
    return Collision.meleeTargets(
        player.x, player.y,    -- Gốc của cung (vị trí player)
        angle, arcHalf, range, -- Hướng, nửa góc, tầm
        targets                -- Danh sách entity cần kiểm tra
    )
end

-- ============================================================
--  THỰC HIỆN ĐÒN CHÉM THƯỜNG (_doMeleeAttack)
--  Áp damage, set cooldown, khởi động swing animation, kích hoạt
--  impact effects, và bật cửa sổ combo cho đòn tiếp theo.
-- ============================================================
function MeleeSlash:_doMeleeAttack(angle, scaling, targets)
    local player = self.player
    local base   = self.skillData.melee.base
    local focus  = base.focus_modifier

    -- === TÍNH SÁT THƯƠNG ===
    -- Sát thương cơ bản × hệ số scaling theo Power Level.
    local dmgBase = base.damage.base * (scaling.damageMult or 1.0)

    -- Nếu Focus: cộng thêm focusBonus (sát thương đơn mục tiêu tập trung hơn).
    local dmg     = player.isFocused and (dmgBase + base.damage.focusBonus) or dmgBase

    -- === ÁP DAMAGE VÀ ĐẨY LÙI LÊN TỪNG MỤC TIÊU TRÚNG ĐÒN ===
    local didHit = false
    for _, hit in ipairs(targets) do
        hit.entity:takeDamage(dmg, { source = "melee", attacker = player })
        
        -- Tính toán vector đẩy lùi
        local dx = hit.entity.x - player.x
        local dy = hit.entity.y - player.y
        local dist = math.sqrt(dx*dx + dy*dy)
        if dist > 0.001 and hit.entity.applyKnockback then
            local force = (base.impact_effect and base.impact_effect.knockbackForce) or 600
            hit.entity:applyKnockback((dx/dist)*force, (dy/dist)*force)
        end
        
        didHit = true
    end

    -- === SET COOLDOWN ===
    -- Đọc từ scaling trước, fallback về base config.
    -- Nếu Focus: nhân với cooldownMult (thường < 1.0, tức cooldown ngắn hơn khi Focus).
    local cd = scaling.cooldown or base.cooldown
    if player.isFocused then cd = cd * (focus.cooldownMult or 0.8) end
    self.cooldown = cd

    -- === KHỞI ĐỘNG SWING ANIMATION ===
    -- Chọn duration theo trạng thái Focus hay không.
    local animCfg  = base.swing_animation
    local swingDur = player.isFocused and focus.swingDuration or animCfg.duration

    self:_startSwingAnim(angle, {
        duration   = swingDur,
        startAngle = animCfg.startAngle,
        endAngle   = animCfg.endAngle,
        easing     = animCfg.easing,
        -- Màu cung thay đổi khi Focus để phản hồi thị giác rõ ràng.
        arcColor   = player.isFocused and focus.arcColor or animCfg.arcColor,
        arcAlpha   = player.isFocused and focus.arcAlpha or animCfg.arcAlpha,
        lineWidth  = animCfg.lineWidth or 2.5,
    })
    
    AudioManager.getInstance():playSFX("slash", 0.8, 0.2)

    -- === HIỆU ỨNG KHI TRÚNG ĐÒN ===
    -- Chỉ kích hoạt nếu thực sự có mục tiêu bị trúng (không waste effect khi chém gió).
    if didHit then
        local imp = base.impact_effect

        -- Flash: màn hình chớp sáng trắng ngắn (~0.08s) để phản hồi thị giác.
        self.impactFlashTimer    = imp.flashDuration or 0.08
        self.impactFlashDuration = imp.flashDuration or 0.08

        -- Hit-stop: tính thời gian "đóng băng" theo số frame / FPS hiện tại.
        -- Dùng FPS thực tế để hiệu ứng nhất quán dù FPS thay đổi.
        -- Guard fps > 0 tránh chia cho 0 nếu timer chưa sẵn sàng.
        local fps = love.timer.getFPS()
        if fps > 0 then
            local hitStopDur = (imp.hitStopFrames or 2) / fps
            self.hitStopTimer = hitStopDur
            if player.combatManager and player.combatManager.timeManager then
                player.combatManager.timeManager:hitStop(hitStopDur)
            end
        end
        
        AudioManager.getInstance():playSFX("hit", 1.0, 0.15)
    end

    -- === MỞ CỬA SỔ COMBO ===
    -- Thông báo cho ComboTracker rằng một hit đã xảy ra.
    -- Tracker sẽ mở cửa sổ thời gian để player có thể nhấn tiếp vào combo.
    if scaling.comboEnabled then
        self.comboTracker:onHit(self.player.abilities:getPowerLevel())
    end

    return true
end

-- ============================================================
--  THỰC HIỆN ĐÒN COMBO (_doComboHit)
--  Xử lý Hit 2, Hit 3,... của chuỗi combo.
--
--  Mỗi hit combo có config riêng (damageMult, rangeMult, hitbox_shape,
--  swingDuration, arcColor, screenShake,...) để tạo cảm giác đa dạng.
--
--  Hướng swing đảo chiều mỗi hit (trái→phải→trái) qua currentDir
--  trong ComboTracker, tạo cảm giác chém qua lại tự nhiên.
-- ============================================================
function MeleeSlash:_doComboHit(scaling)
    local player = self.player
    local base   = self.skillData.melee.base
    local combo  = scaling.combo  -- Bảng chứa config từng hit: hit1, hit2, hit3,...

    -- Lấy tiến trình combo hiện tại: đang ở hit thứ mấy, ratio cửa sổ còn lại.
    local progress = self.comboTracker:getProgress()

    -- Hit tiếp theo = hit hiện tại + 1.
    local nextHit  = progress.hit + 1
    local hitCfg   = combo["hit" .. nextHit]  -- Lấy config của hit tiếp theo

    -- Nếu không có config cho hit này (vượt quá chuỗi combo), reset về trạng thái ban đầu.
    if not hitCfg then
        self.comboTracker:reset()
        return false
    end

    -- Tính góc tấn công từ vị trí player đến chuột (real-time, không dùng angle cũ).
    -- Điều này cho phép player xoay hướng giữa các hit combo.
    local mx, my = love.mouse.getPosition()
    local angle  = math.atan2(my - player.y, mx - player.x)

    -- Gọi onHit để đăng ký hit này với tracker và lấy về hướng swing (1 hoặc -1).
    -- currentDir đảo chiều mỗi hit để animation trông tự nhiên (trái/phải xen kẽ).
    local hitData    = self.comboTracker:onHit(self.player.abilities:getPowerLevel())
    local currentDir = hitData.dir

    -- === TÍNH SÁT THƯƠNG COMBO ===
    -- Base damage × scaling × multiplier riêng của hit này.
    -- Ví dụ: hit3 có damageMult = 1.8 → đòn kết thúc mạnh hơn.
    local dmgBase = base.damage.base * (scaling.damageMult or 1.0) * (hitCfg.damageMult or 1.0)
    local dmg     = player.isFocused and (dmgBase + base.damage.focusBonus) or dmgBase

    -- === TÌM MỤC TIÊU TRONG VÙNG TẤN CÔNG ===
    -- Mỗi hit combo có thể dùng hitbox khác nhau (arc hoặc circle).
    local arcHalf = hitCfg.arcHalfRad or base.hitbox.arcHalfRad
    local range   = base.hitbox.range * (scaling.rangeMult or 1.0) * (hitCfg.rangeMult or 1.0)

    local cm = player.combatManager
    local allTargets = {}
    if cm then
        if cm.enemies then for _, e in ipairs(cm.enemies) do table.insert(allTargets, e) end end
        if cm.boss and not cm.boss.isDead then table.insert(allTargets, cm.boss) end
    end

    local hitTargets

    if hitCfg.hitbox_shape == "circle" then
        -- Hitbox tròn: tấn công toàn bộ xung quanh (ví dụ: đòn xoay cuối chuỗi combo).
        local list = Collision.inRadius(player.x, player.y, range, allTargets)
        -- Wrap thành format { entity, distSq } để đồng nhất với meleeTargets.
        local wrapped = {}
        for _, e in ipairs(list) do
            table.insert(wrapped, { entity = e, distSq = 0 })
        end
        hitTargets = wrapped
    else
        -- Hitbox cung (arc): tấn công theo hướng chuột, giống đòn thường.
        hitTargets = Collision.meleeTargets(
            player.x, player.y,
            angle, arcHalf, range,
            allTargets
        )
    end

    -- Áp damage và đẩy lùi lên từng target trúng đòn.
    local didHit = false
    for _, hit in ipairs(hitTargets) do
        hit.entity:takeDamage(dmg, { source = "melee_combo", attacker = player })
        
        local dx = hit.entity.x - player.x
        local dy = hit.entity.y - player.y
        local dist = math.sqrt(dx*dx + dy*dy)
        if dist > 0.001 and hit.entity.applyKnockback then
            local force = 800 -- Combo có lực đẩy mạnh hơn đòn thường
            hit.entity:applyKnockback((dx/dist)*force, (dy/dist)*force)
        end
        
        didHit = true
    end

    -- === SWING ANIMATION COMBO ===
    -- Nhân góc start/end với currentDir để đảo chiều swing mỗi hit.
    -- Ví dụ: hit1 currentDir = 1 → sweep từ -0.9 đến 0.9
    --        hit2 currentDir = -1 → sweep từ 0.9 đến -0.9 (ngược lại)
    local swingDur   = hitCfg.swingDuration or base.swing_animation.duration
    local easingName = hitCfg.easing        or base.swing_animation.easing
    local arcColor   = hitCfg.arcColor      or base.swing_animation.arcColor
    local arcAlpha   = hitCfg.arcAlpha      or base.swing_animation.arcAlpha

    local startA = base.swing_animation.startAngle * currentDir
    local endA   = base.swing_animation.endAngle   * currentDir

    self:_startSwingAnim(angle, {
        duration   = swingDur,
        startAngle = startA,
        endAngle   = endA,
        easing     = easingName,
        arcColor   = arcColor,
        arcAlpha   = arcAlpha,
        lineWidth  = base.swing_animation.lineWidth or 2.5,
    })
    
    AudioManager.getInstance():playSFX("slash", 0.9, 0.2)

    -- === HIỆU ỨNG KHI TRÚNG ĐÒN COMBO ===
    if didHit then
        local imp = base.impact_effect

        -- Flash mạnh hơn đòn thường một chút (nhân 1.3) để combo feel rõ hơn.
        self.impactFlashTimer    = (imp.flashDuration or 0.08) * 1.3
        self.impactFlashDuration = self.impactFlashTimer

        local fps = love.timer.getFPS()
        if fps > 0 then 
            local hitStopDur = (imp.hitStopFrames or 2) / fps
            self.hitStopTimer = hitStopDur 
            if player.combatManager and player.combatManager.timeManager then
                player.combatManager.timeManager:hitStop(hitStopDur * 1.5) -- combo hit stop hơi lâu hơn chút
            end
        end
        
        AudioManager.getInstance():playSFX("hit", 1.0, 0.2)

        -- Screen shake chỉ ở một số hit combo đặc biệt (thường là hit cuối).
        -- Đọc cấu hình từ hitCfg — không phải mọi hit đều có shake.
        if hitCfg.screenShake then
            local ScreenShake = require 'src.effects.ScreenShake'
            ScreenShake:shake(
                hitCfg.screenShake.intensity or 3,   -- Độ rung (pixel)
                hitCfg.screenShake.duration  or 0.15 -- Thời gian rung (giây)
            )
        end
    end

    -- Cooldown giữa các hit combo ngắn hơn cooldown thường (×0.6).
    -- Nếu không có điều này, chuỗi combo sẽ cảm giác chậm và không liên tục.
    self.cooldown = scaling.cooldown * 0.6

    return true
end

-- ============================================================
--  KHỞI ĐỘNG SWING ANIMATION (_startSwingAnim)
--  Hàm nội bộ dùng chung cho cả đòn thường, đòn combo, VÀ
--  RangedSlash (được gọi từ bên ngoài để đồng bộ hiệu ứng).
--
--  Chỉ lưu trạng thái — thực sự vẽ trong draw().
-- ============================================================
function MeleeSlash:_startSwingAnim(attackAngle, cfg)
    self.attackAngle          = attackAngle                         -- Hướng tấn công (cố định trong suốt animation)
    self.swingActive          = true                                -- Bật cờ để draw() bắt đầu vẽ
    self.swingTimer           = 0                                   -- Reset timer về 0 cho animation mới
    self.swingDuration        = cfg.duration or 0.18               -- Thời lượng animation (giây)
    self.swingStartAngle      = cfg.startAngle or -0.9             -- Góc bắt đầu cung (radian tương đối)
    self.swingEndAngle        = cfg.endAngle or 0.9                -- Góc kết thúc cung (radian tương đối)
    self.swingEasingFn        = Easing.get(cfg.easing or "quadOut") -- Hàm easing, quadOut tạo cảm giác chém dứt khoát
    self.swingArcColor        = cfg.arcColor or { 0.4, 0.9, 1.0 } -- Màu cung kiếm
    self.swingArcAlpha        = cfg.arcAlpha or 0.55               -- Độ trong suốt
    self.swingLineWidth       = cfg.lineWidth or 2.5               -- Độ dày nét vẽ
    self.currentSwingDuration = self.swingDuration                 -- Lưu lại để tính progress ở draw()
end

-- ============================================================
--  VẼ TẤT CẢ HIỆU ỨNG VISUAL (draw)
--  Gồm 3 phần: cung kiếm swing, flash va chạm, chỉ số combo.
-- ============================================================
function MeleeSlash:draw()
    local player = self.player

    -- === PHẦN 1: VẼ CUNG KIẾM (SWING ARC) ===
    if self.swingActive then
        -- Tính tỉ lệ tiến trình animation: 0.0 → 1.0
        local t        = Easing.progress(self.swingTimer, self.swingDuration)

        -- Áp easing để góc thay đổi không đều tuyến tính (trông tự nhiên hơn).
        local easedT   = self.swingEasingFn and self.swingEasingFn(t) or t

        -- Tính góc hiện tại của cung bằng nội suy tuyến tính (lerp) giữa start và end.
        local curAngle = self.swingStartAngle + (self.swingEndAngle - self.swingStartAngle) * easedT

        -- Alpha nhấp nháy theo pulse: to dần rồi nhỏ dần trong suốt animation.
        local alpha    = self.swingArcAlpha * Easing.pulse(t)
        local col      = self.swingArcColor

        -- Tính tầm đánh thực tế (có nhân scaling).
        local range    = self.skillData.melee.base.hitbox.range
                       * (self.player.abilities:_getScaling().rangeMult or 1.0)

        love.graphics.push()
        love.graphics.setColor(col[1], col[2], col[3], alpha)

        -- Độ dày nét tăng khi mới bắt đầu animation (đầu đòn chém dày hơn),
        -- giảm dần về swingLineWidth khi kết thúc. Tạo cảm giác "lực".
        local progress = player._stateMachine and player._stateMachine:getAttackProgress() or 1
        local lineW = self.swingLineWidth * (1 + (1 - progress) * 1.5)
        love.graphics.setLineWidth(lineW)

        -- Vẽ cung từ góc bắt đầu đến góc hiện tại (mở rộng dần theo animation).
        -- "open" = không vẽ đường đóng hai đầu, chỉ vẽ phần cung.
        love.graphics.arc(
            "line", "open",
            player.x, player.y,
            range,
            self.attackAngle + self.swingStartAngle,  -- Góc đầu (tuyệt đối)
            self.attackAngle + curAngle               -- Góc cuối (tuyệt đối, tăng dần)
        )
        love.graphics.setLineWidth(1)  -- Reset về 1 sau khi vẽ
        love.graphics.pop()
    end

    -- === PHẦN 2: VẼ IMPACT FLASH ===
    -- Một vòng tròn trắng mờ chớp sáng ngắn khi trúng đòn.
    -- t tăng từ 0 → 1 theo thời gian đã trôi qua (flashDuration - timer / flashDuration).
    if self.impactFlashTimer > 0 and self.impactFlashDuration > 0 then
        local t     = Easing.progress(self.impactFlashDuration - self.impactFlashTimer, self.impactFlashDuration)
        local alpha = Easing.pulse(t) * 0.6  -- Mờ dần ở hai đầu, rõ nhất ở giữa
        love.graphics.setColor(1, 1, 1, alpha)
        -- Vẽ vòng tròn nhỏ hơn tầm đánh (×0.5) để flash trông tinh tế, không quá to.
        love.graphics.circle("fill", player.x, player.y, self.skillData.melee.base.hitbox.range * 0.5)
    end

    -- === PHẦN 3: VẼ CHỈ SỐ COMBO (COMBO INDICATOR) ===
    -- Hiển thị khi player đã đánh ít nhất 1 hit và cửa sổ combo vẫn còn mở.
    local cp = self.comboTracker:getProgress()
    if cp.hit > 0 and cp.windowRatio > 0 then
        -- Vòng tròn nhấp nháy quanh player, mờ dần khi cửa sổ sắp đóng.
        -- windowRatio: 1.0 = vừa mở, 0.0 = sắp hết.
        -- pulse(1 - windowRatio): nhấp nháy nhanh hơn khi sắp hết thời gian.
        local alpha = cp.windowRatio * 0.7 * Easing.pulse(1 - cp.windowRatio)
        love.graphics.setColor(1, 0.85, 0.2, alpha)  -- Màu vàng cam = "cảnh báo nhẹ"
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", player.x, player.y, self.skillData.melee.base.hitbox.range * 0.4)
        love.graphics.setLineWidth(1)

        -- Các chấm tròn nhỏ bên dưới player thể hiện tiến trình combo: ● ● ○
        -- Số chấm = số hit tối đa trong chuỗi combo.
        -- Chấm đã đánh: màu vàng, filled. Chưa đánh: xám, rỗng.
        for i = 1, cp.maxHits do
            local filled = i <= cp.hit

            -- Căn giữa toàn bộ chuỗi chấm theo chiều ngang dưới player.
            -- Mỗi chấm cách nhau 12px, tổng chuỗi được dịch ra để căn giữa.
            local cx = player.x - (cp.maxHits - 1) * 6 + (i - 1) * 12
            local cy = player.y + 28  -- 28px bên dưới tâm player

            if filled then
                love.graphics.setColor(1, 0.85, 0.2, 0.9)
                love.graphics.circle("fill", cx, cy, 4)  -- Chấm đặc
            else
                love.graphics.setColor(0.5, 0.5, 0.5, 0.5)
                love.graphics.circle("line", cx, cy, 4)  -- Chấm rỗng
            end
        end
    end

    -- Reset màu sau khi vẽ xong — bắt buộc trong LÖVE, không reset sẽ làm hỏng render sau.
    love.graphics.setColor(1, 1, 1, 1)
end

-- ============================================================
--  VẼ DEBUG HITBOX (drawDebug)
--  Chỉ hiển thị khi player đang tấn công HOẶC giữ phím Tab.
--  Dùng để kiểm tra vùng đánh trong quá trình phát triển game.
-- ============================================================
function MeleeSlash:drawDebug()
    local player = self.player
    if player.state == "attacking" or love.keyboard.isDown("tab") then
        local base    = self.skillData.melee.base
        local focus   = base.focus_modifier
        local scaling = self.player.abilities:_getScaling()

        -- Tính tầm và góc hiện tại (có thể đang Focus).
        local range   = base.hitbox.range * (scaling.rangeMult or 1.0)
        local arc     = player.isFocused and focus.arcHalfRad or base.hitbox.arcHalfRad

        -- Vẽ outline hình cung hitbox để developer thấy vùng đánh thực tế.
        Collision.drawMeleeArc(player.x, player.y, self.attackAngle, arc, range)
    end
end

return MeleeSlash