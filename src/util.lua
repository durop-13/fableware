local M = {}

function M.log(msg)
    print("[Fableware] " .. tostring(msg))
end

-- мост к API экзекутора: exec_* в menustate, голое имя как fallback
function M.getApi(name)
    if type(_G) ~= "table" then return nil end
    return rawget(_G, "exec_" .. name) or rawget(_G, name)
end

function M.call(name, ...)
    local fn = M.getApi(name)
    if type(fn) ~= "function" then
        return false, "API function not found: " .. name
    end
    local r = { pcall(fn, ...) }
    if not r[1] then return false, tostring(r[2]) end
    return true, r[2], r[3], r[4], r[5]
end

function M.notify(msg)
    local ok = M.call("notification", tostring(msg))
    if not ok then M.log(msg) end -- в клиенте notification может не быть
end

return M
