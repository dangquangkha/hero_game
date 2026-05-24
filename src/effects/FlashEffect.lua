-- src/effects/FlashEffect.lua
local FlashEffect = {}

-- Shader tô màu thuần túy (giữ nguyên độ trong suốt)
local shaderCode = [[
    extern float flashAmount;
    extern vec3 flashColor;
    
    vec4 effect(vec4 color, Image texture, vec2 texture_coords, vec2 screen_coords) {
        vec4 texcolor = Texel(texture, texture_coords);
        // Trộn màu gốc với màu flash dựa trên mức độ flashAmount
        vec3 finalColor = mix(texcolor.rgb, flashColor, flashAmount);
        return vec4(finalColor, texcolor.a) * color;
    }
]]

function FlashEffect:init()
    local status, shaderOrErr = pcall(love.graphics.newShader, shaderCode)
    if status then
        self.shader = shaderOrErr
    else
        print("Warning: Flash shader not supported or failed to compile.", shaderOrErr)
    end
end

-- Bật shader flash
-- amount: [0..1] mức độ flash (1 là hoàn toàn màu flash)
-- color: bảng màu rgb, mặc định là {1, 1, 1} (trắng)
function FlashEffect:apply(amount, color)
    if not self.shader then return end
    amount = amount or 1.0
    color = color or {1, 1, 1}
    
    self.shader:send("flashAmount", amount)
    self.shader:send("flashColor", color)
    love.graphics.setShader(self.shader)
end

-- Tắt shader flash
function FlashEffect:unapply()
    if self.shader then
        love.graphics.setShader()
    end
end

return FlashEffect
