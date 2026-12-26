local util = require("util")
local M = {}

M.defaults = {
    FW_PRINTONSPAWN = false,
    FW_DEBUG        = false,
}

M.mem = {} -- fallback, если cfg API недоступен

local function clientApi()
    if type(exechack_api) == "table" then return exechack_api end
    return nil
end

-- сырое чтение из cfg, без подстановки дефолтов
local function rawGet(key)
    local fn = util.getApi("cfg_GetValue") -- menustate: exec_cfg_GetValue
    if type(fn) == "function" then
        local ok, v = pcall(fn, key)
        if ok and v ~= nil then return v end
    end
    local c = clientApi() -- client: exechack_api.cfg_GetValue
    if c and type(c.cfg_GetValue) == "function" then
        local ok, v = pcall(c.cfg_GetValue, key)
        if ok and v ~= nil then return v end
    end
    return nil
end

function M.get(key)
    local v = rawGet(key)
    if v ~= nil then return v end
    if M.mem[key] ~= nil then return M.mem[key] end
    return M.defaults[key]
end

function M.set(key, value)
    local fn = util.getApi("cfg_SetValue")
    if type(fn) == "function" then
        local ok = pcall(fn, key, value)
        if ok then return true end
    end
    local c = clientApi()
    if c and type(c.cfg_SetValue) == "function" then
        local ok = pcall(c.cfg_SetValue, key, value)
        if ok then return true end
    end
    M.mem[key] = value -- только память
    return false
end

-- вызывается в menustate: чекбоксы привязаны к ключам, дефолты должны существовать
function M.ensureDefaults()
    for k, v in pairs(M.defaults) do
        if rawGet(k) == nil then M.set(k, v) end
    end
end

return M
