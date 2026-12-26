-- работает только в menustate (loader/fableware.luamenu)
local util = require("util")
local M = {}

function M.init()
    local addTab      = util.getApi("menuaddtab")
    local addLabel    = util.getApi("menuaddlabel")
    local addCheckbox = util.getApi("menuaddcheckbox")
    local addButton   = util.getApi("menuaddbutton")

    if type(addTab) ~= "function" then
        util.log("menu API unavailable: ui.lua must run in menustate")
        return false
    end

    pcall(addTab, "Fableware", function()
        if type(addLabel) == "function" then
            pcall(addLabel, "Каркас Fableware", 15, 15)
        end
        if type(addCheckbox) == "function" then
            -- сигнатура из документации: name, x, y, cfgKey, description
            pcall(addCheckbox, "Print on spawn (демо)", 15, 38, "FW_PRINTONSPAWN",
                "пример переключателя из документации exechack")
        end
        if type(addButton) == "function" then
            pcall(addButton, "Тест уведомления", 15, 75, function()
                util.notify("Fableware: кнопка работает")
            end)
        end
    end)
    return true
end

return M
