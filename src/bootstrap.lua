-- src/bootstrap.lua — связывает модули, выполняется последним
local util   = require("util")
local config = require("config")
local ui     = require("ui")

local wasDown = false
hook.Add("Think", "fableware_menukey", function()
    local down = input.IsKeyDown(config.get("menuKey"))
    if down and not wasDown then
        ui.toggle()
    end
    wasDown = down
end)

util.log("ready, menu key: INSERT")
