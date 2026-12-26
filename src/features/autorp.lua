-- src/features/autorp.lua — авторовые сценарии с задержками (клиент)
-- Запуск: консоль fw_rp <arrest|crime>, кнопки в меню (мост через cfg),
-- или хоткей, привязанный в меню (FW_AUTORP_KEY).
local util   = require("util")
local config = require("config")

local M = {}

-- Сценарии: последовательность реплик.
--   t    — задержка перед репликой, в секундах (до умножения на скорость);
--   text — текст; {target} подставится на ник игрока в прицеле при запуске.
M.sequences = {
    arrest = {
        name = "Арест",
        steps = {
            { t = 0.0, text = "Лицом к стене, руки за голову." },
            { t = 1.6, text = "Раз." },
            { t = 1.6, text = "Два." },
            { t = 1.6, text = "Три. Вы арестованы." },
        },
    },
    crime = {
        name = "Покушение",
        steps = {
            { t = 0.0, text = "Стоять! Полиция." },
            { t = 1.8, text = "Покушение на сотрудника — оружие на землю!" },
            { t = 2.2, text = "Сопротивление бессмысленно, на колени." },
        },
    },
}

local BASE = "FW_AutoRP_step_"

local function now()
    if type(CurTime) == "function" then return CurTime() end
    if type(SysTime) == "function" then return SysTime() end
    return os.clock()
end

local function aimTarget()
    local ok, name = pcall(function()
        local ent = LocalPlayer():GetEyeTrace().Entity
        if IsValid(ent) and ent:IsPlayer() then return ent:Nick() end
    end)
    if ok then return name end
    return nil
end

local function say(text)
    local safe = tostring(text):gsub('"', "'")
    local ok = pcall(function() LocalPlayer():ConCommand('say "' .. safe .. '"') end)
    if not ok then
        pcall(function() RunConsoleCommand("say", safe) end)
    end
end

function M.run(id)
    local seq = M.sequences[id]
    if not seq then
        util.log("autorp: нет сценария '" .. tostring(id) .. "'")
        return false
    end

    if not config.get("FW_AUTORP_ENABLED") then
        util.notify("AutoRP выключен (галка в меню)")
        return false
    end

    local speed = tonumber(config.get("FW_AUTORP_SPEED")) or 1
    if speed <= 0 then speed = 1 end

    local target = aimTarget()
    M.stop()

    for i, step in ipairs(seq.steps) do
        local delay = (tonumber(step.t) or 1) * speed
        local text  = tostring(step.text)
        if target and target ~= "" then
            text = text:gsub("{target}", target)
        end
        local stamp = ("[%s %d/%d]"):format(seq.name, i, #seq.steps)
        timer.Create(BASE .. i, delay, 1, function()
            say(text)
            util.log("autorp " .. stamp .. " " .. text)
        end)
    end

    util.notify(("AutoRP: «%s» запущен (%d шагов)%s")
        :format(seq.name, #seq.steps, target and (", цель: " .. target) or ""))
    return true
end

function M.stop()
    for i = 1, 64 do
        timer.Remove(BASE .. i)
    end
end

local lastTrg, lastKey, nextKeyPoll = nil, false, 0

function M.init()
    -- консольная команда: fw_rp <arrest|crime>
    if type(concommand) == "table" and type(concommand.Add) == "function" then
        concommand.Add("fw_rp", function(_, _, args)
            local id = (args and args[1]) or ""
            if id == "" then
                util.log("usage: fw_rp <arrest|crime>")
                return
            end
            M.run(id)
        end)
        util.log("autorp: команда fw_rp <arrest|crime> готова")
    end

    hook.Add("Think", "FW_AutoRP_bridge", function()
        -- хоткей: FW_AUTORP_KEY хранит код клавиши (пишет menuaddbinder)
        local key = tonumber(config.get("FW_AUTORP_KEY"))
        if key and key > 0 and type(input) == "table" and type(input.IsKeyDown) == "function" then
            local nowT = now()
            if nowT >= nextKeyPoll then
                nextKeyPoll = nowT + 0.05
                local down = false
                pcall(function() down = input.IsKeyDown(key) end)
                if down and not lastKey then
                    M.run(tostring(config.get("FW_AUTORP_KEYSEQ") or "arrest"))
                end
                lastKey = down
            end
        end

        -- мост меню -> клиент: кнопки в menustate инкрементят FW_AUTORP_TRG
        local v = tonumber(config.get("FW_AUTORP_TRG")) or 0
        if lastTrg == nil then lastTrg = v end
        if v ~= lastTrg then
            lastTrg = v
            M.run(tostring(config.get("FW_AUTORP_SEQ") or "arrest"))
        end
    end)

    return true
end

return M
