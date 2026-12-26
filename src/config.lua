-- src/config.lua
local M = {}

M.defaults = {
    menuKey = KEY_INSERT,
    debug   = false,
}

M.values = {} -- runtime-оверрайды; персистентность добавите позже

function M.get(key)
    local v = M.values[key]
    if v == nil then return M.defaults[key] end
    return v
end

function M.set(key, value)
    M.values[key] = value
end

return M
