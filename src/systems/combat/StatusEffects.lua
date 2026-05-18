-- src/systems/combat/StatusEffects.lua
-- ============================================================
--  StatusEffects — Hệ thống Hiệu ứng trạng thái (Buff & Debuff)
--
--  Vai trò:
--    Quản lý các hiệu ứng có thời gian trên thực thể (Player, Boss, Enemy).
--    Cung cấp các API sạch như apply, update, remove, stat modifiers.
--    Hỗ trợ cơ chế cộng dồn (stack) và làm mới thời gian (refresh).
--
--  Cách dùng:
--    local StatusEffects = require 'src.systems.combat.StatusEffects'
--    self.statusEffects = StatusEffects()
--    self.statusEffects:apply("burn", { duration = 3, power = 10 })
-- ============================================================

local class = require 'libs.middleclass.middleclass'

local StatusEffects = class('StatusEffects')

-- ── Định nghĩa các hiệu ứng hợp lệ (Database) ────────────────
local EFFECT_DEFS = {
    -- [ Tầng 1: Đã implement đầy đủ logic ] ──
    burn = {
        maxStacks    = 3,
        tickInterval = 0.5,      -- Gây sát thương mỗi 0.5 giây
        stackMode    = "add",    -- "add" = cộng dồn, "refresh" = reset thời gian
        color        = { 1, 0.4, 0.1 },
    },
    slow = {
        maxStacks    = 1,
        stackMode    = "refresh",
        -- power = hệ số nhân tốc độ di chuyển (ví dụ: 0.5 = chậm đi 50%)
        color        = { 0.3, 0.5, 1 },
    },
    stun = {
        maxStacks    = 1,
        stackMode    = "refresh",
        color        = { 1, 1, 0.2 },
    },
    weaken = {
        maxStacks    = 1,
        stackMode    = "refresh",
        -- power = hệ số nhận sát thương (ví dụ: 1.3 = chịu thêm 30% sát thương)
        color        = { 0.8, 0.2, 0.8 },
    },
    blind = {
        maxStacks    = 1,
        stackMode    = "refresh",
        color        = { 0.1, 0.1, 0.1 },
    },
    shield = {
        maxStacks    = 1,
        stackMode    = "refresh",
        -- power = lượng sát thương hấp thụ được
        color        = { 0.2, 0.8, 1 },
    },

    -- [ Tầng 2: Slot sẵn, sẵn sàng mở rộng sau (Logic = no-op) ] ──
    freeze       = { maxStacks = 1, stackMode = "refresh", color = {0.5, 0.8, 1},   _tier = 2 },
    poison       = { maxStacks = 3, stackMode = "add",     color = {0.3, 0.9, 0.3}, _tier = 2 },
    regenerate   = { maxStacks = 1, stackMode = "refresh", color = {0.2, 1, 0.4},   _tier = 2 },
    berserk      = { maxStacks = 1, stackMode = "refresh", color = {1, 0.1, 0.1},   _tier = 2 },
    invulnerable = { maxStacks = 1, stackMode = "refresh", color = {1, 1, 1},       _tier = 2 },
}

function StatusEffects:initialize()
    -- _active: { [effectName] = { duration, timer, power, stacks, tickTimer } }
    self._active   = {}
    self._onApply  = nil   -- fn(name, entity)
    self._onExpire = nil   -- fn(name, entity)
end

-- ────────────────────────────────────────────────────────────
--  PUBLIC: Áp dụng hiệu ứng
-- ────────────────────────────────────────────────────────────

-- params = { duration = N, power = N, source = entity }
-- Trả về true nếu áp dụng thành công
function StatusEffects:apply(name, params)
    local def = EFFECT_DEFS[name]
    if not def then
        print("[StatusEffects] WARNING: Unknown effect '" .. tostring(name) .. "'")
        return false
    end

    -- Tier 2: Chưa viết logic, no-op nhưng không gây crash
    if def._tier == 2 then 
        print("[StatusEffects] Info: Effect '" .. name .. "' is Tier 2 (placeholder)")
        return false 
    end

    params = params or {}
    local dur   = params.duration or 2.0
    local power = params.power    or 1.0

    local existing = self._active[name]
    if existing then
        if def.stackMode == "refresh" then
            existing.timer    = dur
            existing.duration = dur
            existing.power    = power
        elseif def.stackMode == "add" then
            if existing.stacks < def.maxStacks then
                existing.stacks = existing.stacks + 1
                existing.power  = existing.power + power
            end
            existing.timer    = dur  -- Reset lại thời gian hiệu lực kể cả khi max stack
            existing.duration = dur
        end
    else
        self._active[name] = {
            duration   = dur,
            timer      = dur,
            power      = power,
            stacks     = 1,
            tickTimer  = 0,
        }
        if self._onApply then self._onApply(name, nil) end
    end
    return true
end

-- ────────────────────────────────────────────────────────────
--  PUBLIC: Cập nhật thời gian thực
-- ────────────────────────────────────────────────────────────

-- entity: Đối tượng chịu ảnh hưởng (để gọi takeDamage, hoặc chỉnh stats)
function StatusEffects:update(dt, entity)
    local toRemove = {}

    -- 1. Duyệt qua các hiệu ứng đang hoạt động
    for name, data in pairs(self._active) do
        data.timer = data.timer - dt

        -- Xử lý tick effects (ví dụ: gây sát thương mỗi 0.5s)
        local def = EFFECT_DEFS[name]
        if def and def.tickInterval then
            data.tickTimer = data.tickTimer + dt
            if data.tickTimer >= def.tickInterval then
                data.tickTimer = data.tickTimer - def.tickInterval
                self:_applyTick(name, data, entity)
            end
        end

        -- Nếu hết hạn, đưa vào danh sách chờ xóa
        if data.timer <= 0 then
            table.insert(toRemove, name)
        end
    end

    -- 2. Xóa các hiệu ứng đã hết hạn (Pattern an toàn tránh lỗi pairs trong Lua)
    for _, name in ipairs(toRemove) do
        if self._onExpire then self._onExpire(name, entity) end
        self._active[name] = nil
        print("[StatusEffects] Expired: " .. name)
    end
end

-- ────────────────────────────────────────────────────────────
--  PUBLIC API TIỆN ÍCH
-- ────────────────────────────────────────────────────────────

function StatusEffects:remove(name)
    if self._active[name] then
        if self._onExpire then self._onExpire(name, nil) end
        self._active[name] = nil
    end
end

function StatusEffects:has(name)
    return self._active[name] ~= nil
end

function StatusEffects:get(name)
    return self._active[name]
end

function StatusEffects:getAll()
    return self._active
end

function StatusEffects:clear()
    self._active = {}
end

-- Đăng ký callback khi có hiệu ứng bắt đầu/kết thúc
function StatusEffects:onApply(fn)   self._onApply  = fn end
function StatusEffects:onExpire(fn)  self._onExpire = fn end

-- ────────────────────────────────────────────────────────────
--  STAT MODIFIERS (Tương tác trực tiếp với cách tính chỉ số)
-- ────────────────────────────────────────────────────────────

-- Trả về speed multiplier (1.0 = bình thường)
function StatusEffects:getSpeedMult()
    local slow = self._active.slow
    if slow then return slow.power end
    return 1.0
end

-- Trả về damage received multiplier (1.0 = bình thường)
function StatusEffects:getDamageReceivedMult()
    local weaken = self._active.weaken
    if weaken then return weaken.power end
    return 1.0
end

-- Kiểm tra xem entity có đang bị stun không (không thể di chuyển/đánh)
function StatusEffects:isStunned()
    return self._active.stun ~= nil
end

-- Shield: Absorb damage, trả về lượng damage dư ra sau khi hấp thụ
function StatusEffects:absorbDamage(amount)
    local shield = self._active.shield
    if not shield then return amount end

    if shield.power >= amount then
        shield.power = shield.power - amount
        if shield.power <= 0 then
            self._active.shield = nil
        end
        return 0   -- Hấp thụ hoàn toàn sát thương!
    else
        local remaining = amount - shield.power
        self._active.shield = nil
        return remaining   -- Hấp thụ một phần, trả về lượng damage còn lại
    end
end

-- ────────────────────────────────────────────────────────────
--  DRAWING (Vẽ icon nhỏ phía trên entity)
-- ────────────────────────────────────────────────────────────

function StatusEffects:draw(x, y)
    local i = 0
    for name, data in pairs(self._active) do
        local def = EFFECT_DEFS[name]
        if def then
            local cx = x + i * 14 - 20
            local cy = y - 20

            -- Vẽ viền/nền đen
            love.graphics.setColor(0, 0, 0, 0.6)
            love.graphics.rectangle("fill", cx - 5, cy - 5, 12, 12, 2)

            -- Vẽ thanh thời gian giảm dần
            local c = def.color
            local ratio = data.timer / data.duration
            love.graphics.setColor(c[1], c[2], c[3], 0.8)
            love.graphics.rectangle("fill", cx - 5, cy - 5 + 12 * (1 - ratio), 12, 12 * ratio, 2)

            -- Vẽ số lượng stack nếu có nhiều hơn 1
            if data.stacks and data.stacks > 1 then
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.print(tostring(data.stacks), cx - 3, cy - 4)
            end
            i = i + 1
        end
    end
end

-- ────────────────────────────────────────────────────────────
--  PRIVATE METHODS
-- ────────────────────────────────────────────────────────────

function StatusEffects:_applyTick(name, data, entity)
    -- Gây sát thương theo thời gian từ hiệu ứng Burn
    if name == "burn" and entity and entity.takeDamage then
        entity:takeDamage(data.power, {
            ignoreDefense = false,
            ignoreIFrames = true,   -- Đốt xuyên i-frames để đảm bảo tính thử thách
            silent        = true,
            source        = "burn",
        })
    end
end

return StatusEffects
