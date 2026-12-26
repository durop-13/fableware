-- src/features/netdumper.lua — продвинутый дампер net-сообщений с задержками (клиент)
-- Логирует ВХОДЯЩИЕ и ИСХОДЯЩИЕ net-сообщения: имя, размер, читаемые поля.
-- Данные копятся в очередь и сбрасываются пачкой раз в FW_NETDUMP_FLUSH секунд,
-- чтобы не фризить игру. Лог пишется в fableware/logs/netdump.txt (data-папка).
--
-- Кратко по механике:
--  - входящие: обёртки над колбэками в net.Receivers + будущие регистрации через net.Receive;
--  - исходящие: net.Start + обёртки над net.Write*, сброс на net.SendToServer;
--  - фильтр: подстрока имени (cfg FW_NETDUMP_FILTER, меняется из меню), пусто = всё;
--  - очистка лога из меню: мост через счётчик cfg FW_NETDUMP_CMD.
local util   = require("util")
local config = require("config")

local M = {}

local LOG_DIR   = "fableware/logs"
local LOG_PATH  = LOG_DIR .. "/netdump.txt"
local LOG_OLD   = LOG_PATH .. ".old"
local ROTATE_AT = 262144       -- 256 КБ
local MAX_READS = 12           -- сколько полей фиксировать на сообщение
local MAX_SHOW  = 72           -- макс. длина значения в логе

local enabled   = false
local queue     = {}           -- готовые строки дампа
local current   = nil          -- активное сообщение (входящее или исходящее)
local wrapped   = setmetatable({}, { __mode = "k" }) -- защита от повторной обёртки
local nextCmd   = nil
local nextFlush = 0

-- -----------------------------------------------------------------------------
-- Утилиты
-- -----------------------------------------------------------------------------

local function now()
    if type(CurTime) == "function" then return CurTime() end
    if type(SysTime) == "function" then return SysTime() end
    return os.clock()
end

local function clip(value)
    local s = tostring(value)
    if #s > MAX_SHOW then
        return s:sub(1, MAX_SHOW) .. ("…(+%d)"):format(#s - MAX_SHOW)
    end
    return s
end

local function q(value)
    return "'" .. clip(value):gsub("'", [[\']]) .. "'"
end

local function refreshEnabled()
    enabled = config.get("FW_NETDUMP_ENABLED") and true or false
    return enabled
end

local function netOK()
    return type(net) == "table"
end

-- -----------------------------------------------------------------------------
-- Файловый лог (GMod data-папка)
-- -----------------------------------------------------------------------------

local function appendLog(lines)
    if type(file) ~= "table" then return false end
    local ok = pcall(function() file.CreateDir(LOG_DIR) end)
    if not ok then return false end

    local old = ""
    pcall(function()
        if file.Exists(LOG_PATH, "DATA") then
            old = file.Read(LOG_PATH, "DATA") or ""
        end
    end)

    if #old + #table.concat(lines, "\n") > ROTATE_AT then
        pcall(function()
            if file.Exists(LOG_OLD, "DATA") then file.Delete(LOG_OLD) end
            file.Write(LOG_OLD, old)
        end)
        old = ""
    end

    return pcall(function()
        file.Write(LOG_PATH, old .. table.concat(lines, "\n") .. "\n")
    end)
end

local function clearLog()
    if type(file) ~= "table" then return end
    pcall(function() if file.Exists(LOG_PATH, "DATA") then file.Delete(LOG_PATH) end end)
    pcall(function() if file.Exists(LOG_OLD, "DATA") then file.Delete(LOG_OLD) end end)
    util.log("netdump: лог очищен")
end

-- -----------------------------------------------------------------------------
-- Сбор дампа
-- -----------------------------------------------------------------------------

local function startEntry(dir, name, size)
    return {
        dir  = dir,           -- "IN" / "OUT"
        name = tostring(name or "?"),
        size = tonumber(size),
        parts = {},
        t    = now(),
    }
end

local function record(kind, text)
    if not current then return end
    if #current.parts >= MAX_READS then return end
    current.parts[#current.parts + 1] = kind .. "=" .. text
end

local function finishEntry(entry)
    if not entry then return end
    refreshEnabled()
    if not enabled then return end

    local filter = tostring(config.get("FW_NETDUMP_FILTER") or ""):lower()
    if filter ~= "" and not entry.name:lower():find(filter, 1, true) then
        return
    end

    local line = ("[%s] %s"):format(entry.dir, entry.name)
    if entry.size then
        line = line .. (" (%d бит)"):format(entry.size)
    end
    if #entry.parts > 0 then
        line = line .. "  " .. table.concat(entry.parts, ", ")
    end

    queue[#queue + 1] = os.date("%H:%M:%S ") .. line
end

-- -----------------------------------------------------------------------------
-- Обёртки net.*
-- -----------------------------------------------------------------------------

-- обёртка "с возвратом" (net.Read*): after получает ВЕРНУТОЕ значение и исходные аргументы
local function wrapReadFn(fn, after)
    if wrapped[fn] then return fn end
    local function wrapper(...)
        local v = fn(...)
        after(v, ...)
        return v
    end
    wrapped[fn] = true
    return wrapper
end

-- обёртка "без возврата" (net.Write*, net.Receive, net.Start, net.SendToServer):
-- after получает только исходные аргументы
local function wrapVoidFn(fn, after)
    if wrapped[fn] then return fn end
    local function wrapper(...)
        local results = { fn(...) }
        after(...)
        local unpack = table.unpack or unpack
        return unpack(results)
    end
    wrapped[fn] = true
    return wrapper
end

local READERS = {
    { n = "ReadString",  f = function(v) record("str", q(v)) end },
    { n = "ReadBool",    f = function(v) record("bool", tostring(v)) end },
    { n = "ReadFloat",   f = function(v) record("float", clip(v)) end },
    { n = "ReadDouble",  f = function(v) record("double", clip(v)) end },
    { n = "ReadInt",     f = function(v) record("int", clip(v)) end },
    { n = "ReadUInt",    f = function(v) record("uint", clip(v)) end },
    { n = "ReadVector",  f = function(v) record("vec", clip(v)) end },
    { n = "ReadAngle",   f = function(v) record("ang", clip(v)) end },
    { n = "ReadColor",   f = function(v) record("color", clip(v)) end },
    { n = "ReadEntity",  f = function(v) record("ent", clip(v)) end },
    { n = "ReadData",    f = function(v) record("data", clip(v)) end },
    { n = "ReadHeader",  f = function(v) record("hdr", clip(v)) end },
}

local WRITERS = {
    { n = "WriteString", f = function(v) record("str", q(v)) end },
    { n = "WriteBool",   f = function(v) record("bool", tostring(v)) end },
    { n = "WriteFloat",  f = function(v) record("float", clip(v)) end },
    { n = "WriteDouble", f = function(v) record("double", clip(v)) end },
    { n = "WriteInt",    f = function(v) record("int", clip(v)) end },
    { n = "WriteUInt",   f = function(v) record("uint", clip(v)) end },
    { n = "WriteVector", f = function(v) record("vec", clip(v)) end },
    { n = "WriteAngle",  f = function(v) record("ang", clip(v)) end },
    { n = "WriteColor",  f = function(v) record("color", clip(v)) end },
    { n = "WriteEntity", f = function(v) record("ent", clip(v)) end },
    { n = "WriteData",   f = function(v) record("data", clip(v)) end },
}

local function wrapTableFns(list, wrapper)
    local wrappedCount = 0
    for _, item in ipairs(list) do
        local fn = net[item.n]
        if type(fn) == "function" and not wrapped[fn] then
            net[item.n] = wrapper(fn, item.f)
            wrappedCount = wrappedCount + 1
        end
    end
    return wrappedCount
end

-- wrapReceiver объявлена ниже (forward-декларация): используется в wrapIncoming
local wrapReceiver

local function wrapIncoming()
    -- обёртка будущих регистраций
    if type(net.Receive) == "function" and not wrapped[net.Receive] then
        net.Receive = wrapVoidFn(net.Receive, function(name, fn)
            if type(fn) == "function" and type(net.Receivers) == "table"
                and net.Receivers[name] == fn then
                net.Receivers[name] = wrapReceiver(name, fn)
            end
        end)
    end

    -- обёртка уже зарегистрированных приёмников
    if type(net.Receivers) == "table" then
        for name, fn in pairs(net.Receivers) do
            if type(fn) == "function" and not wrapped[fn] then
                net.Receivers[name] = wrapReceiver(name, fn)
            end
        end
    end
end

local function wrapReceiverImpl(name, fn)
    if wrapped[fn] then return fn end
    local function receiver(len)
        refreshEnabled()
        if not enabled then return fn(len) end
        current = startEntry("IN", name, len)
        local results = { pcall(fn, len) }
        finishEntry(current)
        current = nil
        if not results[1] then
            util.log("netdump: ошибка приёмника '" .. tostring(name) .. "': " .. tostring(results[2]))
            return nil
        end
        local unpack = table.unpack or unpack
        return unpack(results, 2)
    end
    wrapped[fn] = true
    return receiver
end
wrapReceiver = wrapReceiverImpl

local function wrapOutgoing()
    if type(net.Start) == "function" and not wrapped[net.Start] then
        net.Start = wrapVoidFn(net.Start, function(name)
            current = startEntry("OUT", name)
        end)
    end

    if type(net.SendToServer) == "function" and not wrapped[net.SendToServer] then
        net.SendToServer = wrapVoidFn(net.SendToServer, function()
            local entry = current
            current = nil
            finishEntry(entry)
        end)
    end
end

-- -----------------------------------------------------------------------------
-- Отложенный сброс и init
-- -----------------------------------------------------------------------------

local function flush()
    -- кнопка «очистить лог» в меню инкрементит счётчик
    local cmd = tonumber(config.get("FW_NETDUMP_CMD")) or 0
    if nextCmd == nil then nextCmd = cmd end
    if cmd ~= nextCmd then
        nextCmd = cmd
        clearLog()
    end

    refreshEnabled()
    if not enabled or #queue == 0 then return end

    local lines = {}
    for _, line in ipairs(queue) do
        lines[#lines + 1] = line
    end
    queue = {}

    local wrote = appendLog(lines)
    if not wrote then
        for i = #lines, 1, -1 do
            table.insert(queue, 1, lines[i])
        end
    end
    util.log(("netdump: сброшено %d сообщ.%s"):format(#lines,
        wrote and (" -> " .. LOG_PATH) or " (файл недоступен)"))
end

function M.init()
    if not netOK() then
        util.log("netdump: net API недоступен, модуль выключен")
        return false
    end

    refreshEnabled()
    wrapIncoming()
    wrapOutgoing()
    local nRead  = wrapTableFns(READERS, wrapReadFn)
    local nWrite = wrapTableFns(WRITERS, wrapVoidFn)

    timer.Create("FW_NetDump_flush", 1, 0, function()
        local period = tonumber(config.get("FW_NETDUMP_FLUSH")) or 2
        if period < 0.5 then period = 0.5 end
        local nowT = now()
        if nowT < nextFlush then return end
        nextFlush = nowT + period
        flush()
    end)

    util.log(("netdump ready: обёрнуты приёмники + %d reader/%d writer; сброс каждые %s с")
        :format(nRead, nWrite, tostring(config.get("FW_NETDUMP_FLUSH") or 2)))
    return true
end

return M
