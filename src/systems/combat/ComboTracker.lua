-- src/systems/combat/ComboTracker.lua
-- ============================================================
--  ComboTracker — Hệ thống theo dõi chuỗi Combo tấn công (Melee)
--
--  Vai trò:
--    Tách biệt logic combo (hit count, streak count, combo window) 
--    ra khỏi PlayerAbilities để giữ cho code abilities gọn gàng,
--    dễ bảo trì và dễ hiểu hơn.
--
--  Cách dùng:
--    local ComboTracker = require 'src.systems.combat.ComboTracker'
--    self.comboTracker = ComboTracker(self._skillData)
-- ============================================================

local class = require 'libs.middleclass.middleclass'

local ComboTracker = class('ComboTracker')

function ComboTracker:initialize(skillData)
    -- skillData: toàn bộ dữ liệu skills để đọc comboWindow và maxHits
    self._skillData = skillData

    -- Trạng thái combo hiện tại
    self._hit          = 0      -- Hit thứ mấy trong combo hiện tại (0 = chưa bắt đầu)
    self._maxHits      = 1      -- Lấy từ config scaling khi hit bắt đầu
    self._windowTimer  = 0      -- Thời gian còn lại để kích hoạt hit tiếp theo
    self._windowDur    = 0      -- Tổng thời gian của cửa sổ combo (để vẽ UI ratio)
    self._dir          = 1      -- Hướng swing: +1 (xuôi) hoặc -1 (ngược)

    -- Streak (Chuỗi combo hoàn thành liên tiếp mà không bị ngắt)
    self._streakCount  = 0
    self._streakTimer  = 0      -- Thời gian trôi qua kể từ combo cuối cùng
    self._streakTimeout = 3.0   -- Sau 3 giây không đánh trúng, streak sẽ bị reset

    -- Callbacks để giao tiếp với các hệ thống khác (UI, Sound, Score...)
    self._onComboEnd   = nil    -- fn(streakCount, totalHits)
    self._onHitEvent   = nil    -- fn(hitNum, maxHits, isFinisher)
end

-- ────────────────────────────────────────────────────────────
--  CẬP NHẬT (Update loop)
-- ────────────────────────────────────────────────────────────

-- Gọi mỗi frame từ PlayerAbilities:update(dt)
function ComboTracker:update(dt)
    -- 1. Đếm ngược thời gian chờ combo (Combo Window)
    if self._windowTimer > 0 then
        self._windowTimer = self._windowTimer - dt
        if self._windowTimer <= 0 then
            self._windowTimer = 0
            -- Hết thời gian chờ mà player không click tiếp -> kết thúc combo
            if self._hit > 0 then
                self:_endCombo()
            end
        end
    end

    -- 2. Đếm ngược thời gian giữ streak
    if self._hit == 0 and self._streakCount > 0 then
        self._streakTimer = self._streakTimer + dt
        if self._streakTimer >= self._streakTimeout then
            self._streakCount = 0
            self._streakTimer = 0
            print("[ComboTracker] Streak reset due to timeout")
        end
    end
end

-- ────────────────────────────────────────────────────────────
--  PUBLIC METHODS
-- ────────────────────────────────────────────────────────────

-- Gọi khi Player thực hiện đòn đánh (Click)
-- powerLevel: level hiện tại của player để tra cứu config scaling
-- Trả về: table { hit = số_hit, maxHits = số_hit_tối_đa, dir = hướng_swing, isFinisher = true/false }
function ComboTracker:onHit(powerLevel)
    local scaling = self:_getScaling(powerLevel)
    local combo   = scaling and scaling.combo

    -- Xác định số lượng hits tối đa và combo window dựa trên power level
    self._maxHits   = (combo and combo.maxHits) or 1
    self._windowDur = (combo and combo.comboWindow) or 0.45

    -- Tăng số hit hiện tại lên 1
    self._hit = self._hit + 1

    -- Đổi hướng swing mỗi khi sang hit mới
    if self._hit > 1 then
        self._dir = -self._dir
    else
        self._dir = 1  -- Reset hướng về +1 ở hit đầu tiên
    end

    -- Đánh giá xem có phải đòn kết liễu (Finisher) không
    local isFinisher = (self._hit >= self._maxHits) and (self._maxHits > 1)

    -- Gọi event callback nếu có đăng ký
    if self._onHitEvent then
        self._onHitEvent(self._hit, self._maxHits, isFinisher)
    end

    -- Nếu đạt số hit tối đa -> Hoàn thành combo và tăng streak
    if self._hit >= self._maxHits then
        self._streakCount = self._streakCount + 1
        self._streakTimer = 0
        self:_endCombo()
        return { 
            hit = self._maxHits, 
            maxHits = self._maxHits,
            dir = self._dir, 
            isFinisher = true 
        }
    end

    -- Chưa đạt max hits -> Mở combo window chờ click tiếp theo
    self._windowTimer = self._windowDur

    return { 
        hit = self._hit, 
        maxHits = self._maxHits,
        dir = self._dir, 
        isFinisher = false 
    }
end

-- Kiểm tra xem player có thể tiếp tục combo hay không (đang trong combo window)
function ComboTracker:canCombo()
    return self._hit > 0 and self._windowTimer > 0
end

-- Trả về trạng thái hiện tại để vẽ visual indicator (UI/Glow)
function ComboTracker:getProgress()
    local ratio = 0
    if self._windowDur > 0 then
        ratio = self._windowTimer / self._windowDur
    end
    return {
        hit         = self._hit,
        maxHits     = self._maxHits,
        windowRatio = ratio,        -- 1.0 = vừa click, giảm dần về 0.0
        streakCount = self._streakCount,
        dir         = self._dir,
    }
end

-- Reset toàn bộ combo và streak (ví dụ: khi bị quái đánh trúng, chết, hoặc dùng bomb)
function ComboTracker:reset()
    if self._hit > 0 then
        self:_endCombo()
    end
    self._hit         = 0
    self._windowTimer = 0
    self._dir         = 1
    self._streakCount = 0
    self._streakTimer = 0
end

-- ────────────────────────────────────────────────────────────
--  CALLBACK REGISTRATION
-- ────────────────────────────────────────────────────────────

function ComboTracker:onComboEnd(fn)  self._onComboEnd  = fn end
function ComboTracker:onHitEvent(fn)  self._onHitEvent  = fn end

-- ────────────────────────────────────────────────────────────
--  GETTERS
-- ────────────────────────────────────────────────────────────

function ComboTracker:getHit()         return self._hit          end
function ComboTracker:getDir()         return self._dir          end
function ComboTracker:getStreak()      return self._streakCount  end
function ComboTracker:getWindowRatio()
    if self._windowDur <= 0 then return 0 end
    return self._windowTimer / self._windowDur
end

-- ────────────────────────────────────────────────────────────
--  PRIVATE METHODS
-- ────────────────────────────────────────────────────────────

function ComboTracker:_endCombo()
    local totalHits = self._hit
    self._hit         = 0
    self._windowTimer = 0
    self._dir         = 1
    
    if self._onComboEnd then
        self._onComboEnd(self._streakCount, totalHits)
    end
end

function ComboTracker:_getScaling(powerLevel)
    if not self._skillData then return nil end
    local ps = self._skillData.melee
            and self._skillData.melee.power_scaling
    if not ps then return nil end
    return ps[tostring(powerLevel)] or ps["1"]
end

return ComboTracker
