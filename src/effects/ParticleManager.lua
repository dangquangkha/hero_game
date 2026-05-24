-- src/effects/ParticleManager.lua
local ParticleManager = {
    particles = {}
}

-- Cấu hình chung cho particle
local GRAVITY = 800
local FRICTION = 0.95

-- Tạo hiệu ứng hạt nổ ra (pixel splatter)
function ParticleManager:spawnHitParticles(x, y, count, color)
    count = count or 15
    color = color or {0.9, 0.1, 0.2} -- Mặc định màu đỏ (máu/lửa)

    for i = 1, count do
        -- Góc ngẫu nhiên
        local angle = math.random() * math.pi * 2
        -- Vận tốc văng ra ngẫu nhiên
        local speed = math.random(100, 400)
        
        table.insert(self.particles, {
            x = x,
            y = y,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed,
            size = math.random(3, 6),
            color = {color[1], color[2], color[3], 1.0},
            life = math.random() * 0.3 + 0.2, -- Sống từ 0.2 đến 0.5 giây
            maxLife = 0,
        })
        -- Lưu maxLife để tính toán độ mờ dần (fade out)
        self.particles[#self.particles].maxLife = self.particles[#self.particles].life
    end
end

function ParticleManager:update(dt)
    for i = #self.particles, 1, -1 do
        local p = self.particles[i]
        
        p.life = p.life - dt
        if p.life <= 0 then
            table.remove(self.particles, i)
        else
            -- Cập nhật vận tốc (trọng lực, ma sát)
            p.vx = p.vx * math.pow(FRICTION, dt * 60)
            p.vy = p.vy * math.pow(FRICTION, dt * 60) + (GRAVITY * dt)
            
            -- Cập nhật tọa độ
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
            
            -- Cập nhật độ trong suốt (fade)
            p.color[4] = p.life / p.maxLife
        end
    end
end

function ParticleManager:draw()
    for _, p in ipairs(self.particles) do
        love.graphics.setColor(p.color)
        love.graphics.rectangle("fill", p.x - p.size/2, p.y - p.size/2, p.size, p.size)
    end
    love.graphics.setColor(1, 1, 1, 1) -- Reset màu
end

function ParticleManager:clear()
    self.particles = {}
end

return ParticleManager
