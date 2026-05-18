-- src/entities/player/abilities/MeleeSlash.lua
-- ============================================================
--  MeleeSlash — Kỹ năng cận chiến và combo của Player
-- ============================================================

local class        = require 'libs.middleclass.middleclass'
local Collision    = require 'src.utils.math.Collision'
local Easing       = require 'src.utils.math.Easing'
local ComboTracker = require 'src.systems.combat.ComboTracker'

local MeleeSlash = class('MeleeSlash')

function MeleeSlash:initialize(player, skillData)
    self.player     = player
    self.skillData  = skillData

    -- Cooldown và animation state
    self.cooldown             = 0
    self.swingActive          = false
    self.swingTimer           = 0
    self.swingDuration        = 0
    self.swingStartAngle      = 0
    self.swingEndAngle        = 0
    self.swingEasingFn        = nil
    self.swingArcColor        = { 0.4, 0.9, 1.0 }
    self.swingArcAlpha        = 0.55
    self.swingLineWidth       = 2.5
    self.attackAngle          = 0
    self.currentSwingDuration = 0

    -- Combo Tracker
    self.comboTracker = ComboTracker(skillData)

    -- Hiệu ứng va chạm
    self.impactFlashTimer    = 0
    self.impactFlashDuration = 0
    self.hitStopTimer        = 0
end

function MeleeSlash:update(dt)
    -- Countdown cooldown
    if self.cooldown > 0 then
        self.cooldown = math.max(0, self.cooldown - dt)
    end

    -- Cập nhật combo tracker
    self.comboTracker:update(dt)

    -- Cập nhật swing animation
    if self.swingActive then
        self.swingTimer = self.swingTimer + dt
        if self.swingTimer >= self.swingDuration then
            self.swingActive = false
            self.swingTimer  = self.swingDuration
        end
    end

    -- Countdown impact flash
    if self.impactFlashTimer > 0 then
        self.impactFlashTimer = math.max(0, self.impactFlashTimer - dt)
    end

    -- Countdown hit stop
    if self.hitStopTimer > 0 then
        self.hitStopTimer = math.max(0, self.hitStopTimer - dt)
    end
end

---Kích hoạt tấn công cận chiến
---@param angle number Góc tấn công (player -> mouse)
---@param scaling table Cấu hình scaling theo Power Level
---@return boolean true nếu tấn công thành công
function MeleeSlash:tryAttack(angle, scaling)
    -- Kiểm tra xem có thể combo tiếp không
    local canCombo = scaling.comboEnabled and self.comboTracker:canCombo()
    if canCombo then
        return self:_doComboHit(scaling)
    end

    -- Đòn chém thường (Hit 1)
    if self.cooldown > 0 then return false end

    local targets = self:_getMeleeTargets(angle, scaling)
    return self:_doMeleeAttack(angle, scaling, targets)
end

function MeleeSlash:_getMeleeTargets(angle, scaling)
    local player  = self.player
    local base    = self.skillData.melee.base
    local focus   = base.focus_modifier

    local range   = base.hitbox.range * (scaling.rangeMult or 1.0)
    local arcHalf = base.hitbox.arcHalfRad

    if player.isFocused then
        range   = range   * (focus.rangeMult or 0.75)
        arcHalf = focus.arcHalfRad or arcHalf
    end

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

    return Collision.meleeTargets(
        player.x, player.y,
        angle, arcHalf, range,
        targets
    )
end

function MeleeSlash:_doMeleeAttack(angle, scaling, targets)
    local player = self.player
    local base   = self.skillData.melee.base
    local focus  = base.focus_modifier

    -- Tính damage
    local dmgBase = base.damage.base * (scaling.damageMult or 1.0)
    local dmg     = player.isFocused and (dmgBase + base.damage.focusBonus) or dmgBase

    -- Áp damage lên các target trúng đòn
    local didHit = false
    for _, hit in ipairs(targets) do
        hit.entity:takeDamage(dmg, { source = "melee", attacker = player })
        didHit = true
    end

    -- Thiết lập Cooldown
    local cd = scaling.cooldown or base.cooldown
    if player.isFocused then cd = cd * (focus.cooldownMult or 0.8) end
    self.cooldown = cd

    -- Bắt đầu swing animation
    local animCfg  = base.swing_animation
    local swingDur = player.isFocused and focus.swingDuration or animCfg.duration

    self:_startSwingAnim(angle, {
        duration   = swingDur,
        startAngle = animCfg.startAngle,
        endAngle   = animCfg.endAngle,
        easing     = animCfg.easing,
        arcColor   = player.isFocused and focus.arcColor or animCfg.arcColor,
        arcAlpha   = player.isFocused and focus.arcAlpha or animCfg.arcAlpha,
        lineWidth  = animCfg.lineWidth or 2.5,
    })

    -- Hiệu ứng Impact & Hit-stop
    if didHit then
        local imp = base.impact_effect
        self.impactFlashTimer    = imp.flashDuration or 0.08
        self.impactFlashDuration = imp.flashDuration or 0.08
        local fps = love.timer.getFPS()
        if fps > 0 then
            self.hitStopTimer = (imp.hitStopFrames or 2) / fps
        end
    end

    -- Thiết lập combo
    if scaling.comboEnabled then
        self.comboTracker:onHit(self.player.abilities:getPowerLevel())
    end

    return true
end

function MeleeSlash:_doComboHit(scaling)
    local player = self.player
    local base   = self.skillData.melee.base
    local combo  = scaling.combo

    local progress = self.comboTracker:getProgress()
    local nextHit  = progress.hit + 1
    local hitCfg   = combo["hit" .. nextHit]
    if not hitCfg then
        self.comboTracker:reset()
        return false
    end

    local mx, my = love.mouse.getPosition()
    local angle  = math.atan2(my - player.y, mx - player.x)

    -- ComboTracker onHit tự động chuyển hướng swing
    local hitData    = self.comboTracker:onHit(self.player.abilities:getPowerLevel())
    local currentDir = hitData.dir

    -- Tính damage
    local dmgBase = base.damage.base * (scaling.damageMult or 1.0) * (hitCfg.damageMult or 1.0)
    local dmg     = player.isFocused and (dmgBase + base.damage.focusBonus) or dmgBase

    -- Tìm target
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
        local list = Collision.inRadius(player.x, player.y, range, allTargets)
        local wrapped = {}
        for _, e in ipairs(list) do
            table.insert(wrapped, { entity = e, distSq = 0 })
        end
        hitTargets = wrapped
    else
        hitTargets = Collision.meleeTargets(
            player.x, player.y,
            angle, arcHalf, range,
            allTargets
        )
    end

    local didHit = false
    for _, hit in ipairs(hitTargets) do
        hit.entity:takeDamage(dmg, { source = "melee_combo", attacker = player })
        didHit = true
    end

    -- Bắt đầu swing animation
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

    -- Impact flash & screen shake
    if didHit then
        local imp = base.impact_effect
        self.impactFlashTimer    = (imp.flashDuration or 0.08) * 1.3
        self.impactFlashDuration = self.impactFlashTimer
        local fps = love.timer.getFPS()
        if fps > 0 then self.hitStopTimer = (imp.hitStopFrames or 2) / fps end

        if hitCfg.screenShake then
            local ScreenShake = require 'src.effects.ScreenShake'
            ScreenShake:shake(
                hitCfg.screenShake.intensity or 3,
                hitCfg.screenShake.duration  or 0.15
            )
        end
    end

    self.cooldown = scaling.cooldown * 0.6 -- Cooldown ngắn hơn giữa combo hits

    return true
end

function MeleeSlash:_startSwingAnim(attackAngle, cfg)
    self.attackAngle          = attackAngle
    self.swingActive          = true
    self.swingTimer           = 0
    self.swingDuration        = cfg.duration or 0.18
    self.swingStartAngle      = cfg.startAngle or -0.9
    self.swingEndAngle        = cfg.endAngle or 0.9
    self.swingEasingFn        = Easing.get(cfg.easing or "quadOut")
    self.swingArcColor        = cfg.arcColor or { 0.4, 0.9, 1.0 }
    self.swingArcAlpha        = cfg.arcAlpha or 0.55
    self.swingLineWidth       = cfg.lineWidth or 2.5
    self.currentSwingDuration = self.swingDuration
end

function MeleeSlash:draw()
    local player = self.player

    -- Vẽ đòn chém (swing arc animation)
    if self.swingActive then
        local t        = Easing.progress(self.swingTimer, self.swingDuration)
        local easedT   = self.swingEasingFn and self.swingEasingFn(t) or t
        local curAngle = self.swingStartAngle + (self.swingEndAngle - self.swingStartAngle) * easedT
        local alpha    = self.swingArcAlpha * Easing.pulse(t)
        local col      = self.swingArcColor
        local range    = self.skillData.melee.base.hitbox.range
                       * (self.player.abilities:_getScaling().rangeMult or 1.0)

        love.graphics.push()
        love.graphics.setColor(col[1], col[2], col[3], alpha)

        local progress = player._stateMachine and player._stateMachine:getAttackProgress() or 1
        local lineW = self.swingLineWidth * (1 + (1 - progress) * 1.5)
        love.graphics.setLineWidth(lineW)

        love.graphics.arc(
            "line", "open",
            player.x, player.y,
            range,
            self.attackAngle + self.swingStartAngle,
            self.attackAngle + curAngle
        )
        love.graphics.setLineWidth(1)
        love.graphics.pop()
    end

    -- Vẽ impact flash
    if self.impactFlashTimer > 0 and self.impactFlashDuration > 0 then
        local t     = Easing.progress(self.impactFlashDuration - self.impactFlashTimer, self.impactFlashDuration)
        local alpha = Easing.pulse(t) * 0.6
        love.graphics.setColor(1, 1, 1, alpha)
        love.graphics.circle("fill", player.x, player.y, self.skillData.melee.base.hitbox.range * 0.5)
    end

    -- Vẽ combo visual indicator
    local cp = self.comboTracker:getProgress()
    if cp.hit > 0 and cp.windowRatio > 0 then
        -- Vòng tròn nhỏ nhấp nháy báo hiệu combo window mở
        local alpha = cp.windowRatio * 0.7 * Easing.pulse(1 - cp.windowRatio)
        love.graphics.setColor(1, 0.85, 0.2, alpha)
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", player.x, player.y, self.skillData.melee.base.hitbox.range * 0.4)
        love.graphics.setLineWidth(1)

        -- Chấm nhỏ thể hiện số hit đã đánh: ● ● ○
        for i = 1, cp.maxHits do
            local filled = i <= cp.hit
            local cx = player.x - (cp.maxHits - 1) * 6 + (i - 1) * 12
            local cy = player.y + 28
            if filled then
                love.graphics.setColor(1, 0.85, 0.2, 0.9)
                love.graphics.circle("fill", cx, cy, 4)
            else
                love.graphics.setColor(0.5, 0.5, 0.5, 0.5)
                love.graphics.circle("line", cx, cy, 4)
            end
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function MeleeSlash:drawDebug()
    local player = self.player
    if player.state == "attacking" or love.keyboard.isDown("tab") then
        local base    = self.skillData.melee.base
        local focus   = base.focus_modifier
        local scaling = self.player.abilities:_getScaling()
        local range   = base.hitbox.range * (scaling.rangeMult or 1.0)
        local arc     = player.isFocused and focus.arcHalfRad or base.hitbox.arcHalfRad

        Collision.drawMeleeArc(player.x, player.y, self.attackAngle, arc, range)
    end
end

return MeleeSlash
