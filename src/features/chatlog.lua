-- src/features/chatlog.lua — лог чата с задержкой и ротацией (клиент)
-- Пишет все сообщения чата (включая свои) с таймстампами в
-- fableware/logs/chatlog_<дата>.txt, сброс пачкой раз в 5 секунд.
-- Полезно для RP: потом можно поднять лог событий/нарушений.
-- Очистка из меню: мост через счётчик cfg FW_CHATLOG_CMD.
local util   = require("util")
local config = require("config")

local M = {}

local LOG_DIR     = "fableware/logs"
local ROTATE_AT   = 262144   -- 256 КБ
local FLUSH_EVERY = 5        -- секунд между сбросами
local FLUSH_AT    = 50       -- или досрочно при таком числе строк

local buffer  = {}
local nextCmd = nil

local function logPath()
    local ok, stamp = pcall(function() return os.date("%Y-%m-%d") end)
    if not ok or not stamp then stamp = "unknown" end
    return LOG_DIR .. "/chatlog_" .. stamp .. ".txt"
end

local function clearLog()
    if type(file) ~= "table" then return end
    local path = logPath()
    pcall(function()
        if file.Exists(path, "DATA") then file.Delete(path) end
    end)
    pcall(function()
        if file.Exists(path .. ".old", "DATA") then file.Delete(path .. ".old") end
    end)
    util.log("chatlog: лог очищен")
end

local function flush()
    -- кнопка «очистить лог» в меню инкрементит счётчик
    local cmd = tonumber(config.get("FW_CHATLOG_CMD")) or 0
    if nextCmd == nil then nextCmd = cmd end
    if cmd ~= nextCmd then
        nextCmd = cmd
        clearLog()
    end

    if #buffer == 0 then return end
    if not config.get("FW_CHATLOG_ENABLED") then
        buffer = {}
        return
    end
    if type(file) ~= "table" then return end

    local path = logPath()
    local old = ""
    pcall(function()
        if file.Exists(path, "DATA") then old = file.Read(path, "DATA") or "" end
    end)

    local lines = buffer
    local count = #lines
    local add = table.concat(lines, "\n")
    buffer = {}

    if #old + #add > ROTATE_AT then
        pcall(function()
            if file.Exists(path .. ".old", "DATA") then file.Delete(path .. ".old") end
            file.Write(path .. ".old", old)
        end)
        old = ""
    end

    local wrote = pcall(function() file.Write(path, old .. add .. "\n") end)
    if not wrote then
        for i = #lines, 1, -1 do
            table.insert(buffer, 1, lines[i])
        end
    end
    util.log(("chatlog: +%d строк -> %s%s"):format(count, path, wrote and "" or " (ошибка записи)"))
end

function M.init()
    hook.Add("OnPlayerChat", "FW_ChatLog", function(ply, text, teamChat, isDead)
        if not config.get("FW_CHATLOG_ENABLED") then return end

        local nick = "Console"
        pcall(function()
            if IsValid(ply) and ply:IsPlayer() then nick = ply:Nick() end
        end)

        local prefix = ""
        if teamChat then prefix = prefix .. "[TEAM] " end
        if isDead then prefix = prefix .. "[МЁРТВ] " end

        local ok, stamp = pcall(function() return os.date("%H:%M:%S") end)
        if not ok then stamp = "?" end

        buffer[#buffer + 1] = ("[%s] %s%s: %s"):format(stamp, prefix, nick, tostring(text))
        if #buffer >= FLUSH_AT then flush() end
    end)

    timer.Create("FW_ChatLog_flush", FLUSH_EVERY, 0, flush)

    util.log("chatlog ready: сброс каждые " .. FLUSH_EVERY .. " с")
    return true
end

return M
