-- src/menu_bootstrap.lua — entry меню-бандла
local util   = require("util")
local config = require("config")
local ui     = require("ui")

config.ensureDefaults()
if ui.init() then
    util.log("menu ready")
end
