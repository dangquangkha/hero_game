-- src/systems/AudioManager.lua
local class = require 'libs.middleclass.middleclass'

local AudioManager = class('AudioManager')

-- Khởi tạo Singleton pattern (chỉ cần 1 audio manager)
local instance = nil

function AudioManager.getInstance()
    if not instance then
        instance = AudioManager()
    end
    return instance
end

function AudioManager:initialize()
    self.sounds = {}
    self.enabled = true
    
    -- Danh sách các âm thanh (cần load file thật sau này)
    -- self:loadSound("slash", "assets/sounds/slash.ogg")
    -- self:loadSound("hit", "assets/sounds/hit.ogg")
    -- self:loadSound("graze", "assets/sounds/graze.ogg")
end

function AudioManager:loadSound(alias, filepath)
    local status, src = pcall(love.audio.newSource, filepath, "static")
    if status and src then
        self.sounds[alias] = src
    else
        print("[AudioManager] Failed to load sound: " .. filepath)
    end
end

--- Phát âm thanh với độ biến thiên cao độ (Pitch)
---@param alias string Tên âm thanh đã load
---@param volume number? Âm lượng (0.0 đến 1.0)
---@param pitchVariance number? Độ chênh lệch pitch (vd: 0.1 nghĩa là pitch từ 0.9 đến 1.1)
function AudioManager:playSFX(alias, volume, pitchVariance)
    if not self.enabled then return end
    
    local source = self.sounds[alias]
    if not source then
        -- Tạm thời in ra log để debug vì chưa có file âm thanh thực
        -- print("[AudioManager] Play SFX: " .. alias)
        return
    end
    
    -- Clone source để có thể phát đè lên nhau (layering)
    local clone = source:clone()
    clone:setVolume(volume or 1.0)
    
    -- Random pitch để tạo cảm giác tự nhiên
    local variance = pitchVariance or 0.1
    local pitch = 1.0 + (math.random() * variance * 2 - variance)
    clone:setPitch(pitch)
    
    clone:play()
end

return AudioManager
