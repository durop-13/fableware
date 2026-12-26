--[[
    build.lua — dev-инструмент, запускается обычным Lua/LuaJIT из корня репо:
        lua build.lua 0.1.0 "текст заметки"

    Собирает два бандла:
      loader/fableware.luamenu  (menustate: util, config, ui, menu_bootstrap)
      loader/main.lua           (client:    util, config, features/*, bootstrap)
    Считает SHA-256 клиентского бандла и пишет manifest.json.
    Секция SHA-256 идентична loader.luamenu — при правках синхронизировать обе.
]]

local REPO = {
    user   = "durop-13",
    name   = "fableware",
    branch = "main",
}

-- Два таргета: меню живёт в menustate, поведение — в клиентской песочнице.
-- entry-модуль всегда последний в списке.
local TARGETS = {
    {
        modules = { "util", "config", "ui", "menu_bootstrap" },
        entry   = "menu_bootstrap",
        out     = "loader/fableware.luamenu",
    },
    {
        modules = { "util", "config", "features/autorp", "features/netdumper",
                    "features/chatlog", "bootstrap" },
        entry   = "bootstrap",
        out     = "loader/main.lua",
    },
}

-- -----------------------------------------------------------------------------
-- Файлы
-- -----------------------------------------------------------------------------

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local function writeFile(path, s)
    local f = assert(io.open(path, "wb")) -- "wb": Windows не подменит LF на CRLF
    f:write(s)
    f:close()
end

local function normalize(s)
    if s:sub(1, 3) == "\239\187\191" then s = s:sub(4) end -- UTF-8 BOM от виндовых редакторов
    s = s:gsub("\r\n", "\n")
    s = s:gsub("\r", "\n")
    return s
end

-- -----------------------------------------------------------------------------
-- Pure-Lua SHA-256 (bit/bit32 fast-path + arithmetic fallback)
-- -----------------------------------------------------------------------------

local U32 = 4294967296
local floor = math.floor

local bitLib = (type(bit) == "table" and type(bit.band) == "function") and bit
    or (type(bit32) == "table" and type(bit32.band) == "function") and bit32
    or nil

local function u32(value)
    return value % U32
end

local band, bxor, bnot, rshift, ror, add32

if bitLib then
    local b_band, b_bxor, b_bnot = bitLib.band, bitLib.bxor, bitLib.bnot
    local b_rshift, b_ror = bitLib.rshift, bitLib.ror or bitLib.rrotate

    band = function(a, b) return u32(b_band(a, b)) end
    bxor = function(a, b) return u32(b_bxor(a, b)) end
    bnot = function(a) return u32(b_bnot(a)) end
    rshift = function(a, n) return u32(b_rshift(a, n)) end
    ror = function(a, n)
        if b_ror then
            return u32(b_ror(a, n))
        end
        a = u32(a)
        local low = a % (2 ^ n)
        return u32(rshift(a, n) + low * (2 ^ (32 - n)))
    end
else
    local function bitOp2(a, b, isXor)
        a, b = u32(a), u32(b)
        local res, place = 0, 1
        for _ = 1, 32 do
            local abit = a % 2
            local bbit = b % 2
            if isXor then
                if abit ~= bbit then res = res + place end
            else
                if abit == 1 and bbit == 1 then res = res + place end
            end
            a = floor(a / 2)
            b = floor(b / 2)
            place = place * 2
        end
        return res
    end

    band = function(a, b) return bitOp2(a, b, false) end
    bxor = function(a, b) return bitOp2(a, b, true) end
    bnot = function(a) return 4294967295 - u32(a) end
    rshift = function(a, n) return floor(u32(a) / (2 ^ n)) end
    ror = function(a, n)
        a = u32(a)
        local low = a % (2 ^ n)
        return u32(rshift(a, n) + low * (2 ^ (32 - n)))
    end
end

add32 = function(a, b, c, d, e)
    local sum = a + (b or 0) + (c or 0) + (d or 0) + (e or 0)
    return sum % U32
end

local SHA256_K = {
    0x428A2F98, 0x71374491, 0xB5C0FBCF, 0xE9B5DBA5,
    0x3956C25B, 0x59F111F1, 0x923F82A4, 0xAB1C5ED5,
    0xD807AA98, 0x12835B01, 0x243185BE, 0x550C7DC3,
    0x72BE5D74, 0x80DEB1FE, 0x9BDC06A7, 0xC19BF174,
    0xE49B69C1, 0xEFBE4786, 0x0FC19DC6, 0x240CA1CC,
    0x2DE92C6F, 0x4A7484AA, 0x5CB0A9DC, 0x76F988DA,
    0x983E5152, 0xA831C66D, 0xB00327C8, 0xBF597FC7,
    0xC6E00BF3, 0xD5A79147, 0x06CA6351, 0x14292967,
    0x27B70A85, 0x2E1B2138, 0x4D2C6DFC, 0x53380D13,
    0x650A7354, 0x766A0ABB, 0x81C2C92E, 0x92722C85,
    0xA2BFE8A1, 0xA81A664B, 0xC24B8B70, 0xC76C51A3,
    0xD192E819, 0xD6990624, 0xF40E3585, 0x106AA070,
    0x19A4C116, 0x1E376C08, 0x2748774C, 0x34B0BCB5,
    0x391C0CB3, 0x4ED8AA4A, 0x5B9CCA4F, 0x682E6FF3,
    0x748F82EE, 0x78A5636F, 0x84C87814, 0x8CC70208,
    0x90BEFFFA, 0xA4506CEB, 0xBEF9A3F7, 0xC67178F2
}

local char, byte, format, rep = string.char, string.byte, string.format, string.rep

local function toU32BE(value)
    return char(
        floor(value / 16777216) % 256,
        floor(value / 65536) % 256,
        floor(value / 256) % 256,
        value % 256
    )
end

local function sha256(message)
    local len = #message
    local bitLength = len * 8
    local highBits = floor(bitLength / U32)
    local lowBits = bitLength % U32

    local zeroCount = (55 - len) % 64
    local padded = message .. char(0x80)
        .. rep("\0", zeroCount)
        .. toU32BE(highBits)
        .. toU32BE(lowBits)

    local h0, h1, h2, h3 = 0x6A09E667, 0xBB67AE85, 0x3C6EF372, 0xA54FF53A
    local h4, h5, h6, h7 = 0x510E527F, 0x9B05688C, 0x1F83D9AB, 0x5BE0CD19
    local w = {}

    for offset = 1, #padded, 64 do
        for i = 0, 15 do
            local p = offset + i * 4
            local b1, b2, b3, b4 = byte(padded, p, p + 3)
            w[i + 1] = b1 * 16777216 + b2 * 65536 + b3 * 256 + b4
        end

        for i = 17, 64 do
            local x = w[i - 15]
            local y = w[i - 2]
            local s0 = bxor(bxor(ror(x, 7), ror(x, 18)), rshift(x, 3))
            local s1 = bxor(bxor(ror(y, 17), ror(y, 19)), rshift(y, 10))
            w[i] = add32(w[i - 16], s0, w[i - 7], s1)
        end

        local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7

        for i = 1, 64 do
            local sum1 = bxor(bxor(ror(e, 6), ror(e, 11)), ror(e, 25))
            local choose = bxor(band(e, f), band(bnot(e), g))
            local temp1 = add32(h, sum1, choose, SHA256_K[i], w[i])

            local sum0 = bxor(bxor(ror(a, 2), ror(a, 13)), ror(a, 22))
            local majority = bxor(bxor(band(a, b), band(a, c)), band(b, c))
            local temp2 = add32(sum0, majority)

            h, g, f, e = g, f, e, add32(d, temp1)
            d, c, b, a = c, b, a, add32(temp1, temp2)
        end

        h0 = add32(h0, a)
        h1 = add32(h1, b)
        h2 = add32(h2, c)
        h3 = add32(h3, d)
        h4 = add32(h4, e)
        h5 = add32(h5, f)
        h6 = add32(h6, g)
        h7 = add32(h7, h)
    end

    return format("%08x%08x%08x%08x%08x%08x%08x%08x", h0, h1, h2, h3, h4, h5, h6, h7)
end

-- -----------------------------------------------------------------------------
-- Сборка
-- -----------------------------------------------------------------------------

local function jsonString(s)
    s = s:gsub("\\", "\\\\"):gsub('"', '\\"')
    s = s:gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
    s = s:gsub("%c", function(c) return format("\\u%04x", byte(c)) end)
    return '"' .. s .. '"'
end

local function buildBundle(modules, entry)
    assert(modules[#modules] == entry, "entry module must be last: " .. entry)

    local parts = {}
    parts[#parts + 1] = "-- generated by build.lua — do not edit\n"
    parts[#parts + 1] = "-- modules: " .. table.concat(modules, ", ") .. "\n"

    -- Мини-рантайм модулей: local require тенит глобальный только внутри бандла,
    -- _G не загрязняется, каждый модуль живёт в своей функции (свои локалы).
    parts[#parts + 1] = [=[
local __defs, __cache, __loading = {}, {}, {}
local function require(name)
    if __cache[name] ~= nil then return __cache[name] end
    assert(__defs[name], "module not found: " .. name)
    assert(not __loading[name], "circular require: " .. name)
    __loading[name] = true
    local result = __defs[name]()
    __loading[name] = nil
    if result == nil then result = true end
    __cache[name] = result
    return result
end
]=]

    for _, name in ipairs(modules) do
        local src = normalize(readFile("src/" .. name .. ".lua"))
        parts[#parts + 1] = format("__defs[%q] = function()\n%s\nend\n", name, src)
    end

    parts[#parts + 1] = format("require(%q)\n", entry)
    return table.concat(parts)
end

local clientHash
for _, t in ipairs(TARGETS) do
    local bundle = buildBundle(t.modules, t.entry)
    writeFile(t.out, bundle)
    local hash = sha256(bundle)
    print(("[build] %s: %d bytes, sha256 %s"):format(t.out, #bundle, hash))
    if t.out == "loader/main.lua" then
        clientHash = hash
    end
end
assert(clientHash, "client target (loader/main.lua) not found in TARGETS")

local version = (arg and arg[1]) or os.date("%Y.%m.%d") -- дата только в манифесте, не в бандле
local note    = (arg and arg[2]) or "без заметок"
local url = format("https://raw.githubusercontent.com/%s/%s/%s/loader/main.lua",
    REPO.user, REPO.name, REPO.branch)

local manifest = "{\n"
    .. '  "version": ' .. jsonString(version)    .. ",\n"
    .. '  "sha256": '  .. jsonString(clientHash) .. ",\n"
    .. '  "url": '     .. jsonString(url)        .. ",\n"
    .. '  "note": '    .. jsonString(note)       .. "\n}\n"
writeFile("manifest.json", manifest)

print("[build] manifest.json (" .. version .. ") -> loader/main.lua")
