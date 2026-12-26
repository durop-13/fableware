-- src/ui.lua — menustate-интерфейс Fableware (табы: главное, AutoRP, NetDumper, ChatLog)
-- Все виджеты по документации exechack:
--   menuaddtab(name, fn), menuaddlabel(text, x, y[, fontSize, w, h]),
--   menuaddcheckbox(name, x, y, cfgKey, description),
--   menuaddbutton(name, x, y, fn), menuaddslider(name, x, y, min, max, cfgKey),
--   menuaddtextentry(x, y, size, onChange(text)),
--   menuaddbinder(label, x, y, cfgKey), combobox(x, y, cfgKey, options, name)
local util   = require("util")
local config = require("config")
local M      = {}

local VERSION = "0.2.1"

-- инкремент cfg-счётчика: мост кнопок меню в клиентскую часть
local function bump(key, seqKey, seqValue)
    local cur = tonumber(config.get(key)) or 0
    config.set(key, cur + 1)
    if seqKey and seqValue then
        config.set(seqKey, seqValue)
    end
end

function M.init()
    local addTab      = util.getApi("menuaddtab")
    local addLabel    = util.getApi("menuaddlabel")
    local addCheckbox = util.getApi("menuaddcheckbox")
    local addButton   = util.getApi("menuaddbutton")
    local addSlider   = util.getApi("menuaddslider")
    local addText     = util.getApi("menuaddtextentry")
    local addBinder   = util.getApi("menuaddbinder")
    local addCombo    = util.getApi("combobox")

    if type(addTab) ~= "function" then
        util.log("menu API unavailable: ui.lua must run in menustate")
        return false
    end

    -- ------------------------------------------------------------------ главное
    pcall(addTab, "Fableware", function()
        if type(addLabel) == "function" then
            pcall(addLabel, "Fableware v" .. VERSION .. " — каркас для exechack lua", 15, 15, 14, 260, 20)
        end
        if type(addCheckbox) == "function" then
            pcall(addCheckbox, "Print on spawn (демо)", 15, 45, "FW_PRINTONSPAWN",
                "пример переключателя из документации exechack")
            pcall(addCheckbox, "Debug-логи", 15, 75, "FW_DEBUG",
                "подробный вывод в консоль")
        end
        if type(addButton) == "function" then
            pcall(addButton, "Тест уведомления", 15, 110, function()
                util.notify("Fableware v" .. VERSION .. ": кнопка работает")
            end)
        end
    end)

    -- ------------------------------------------------------------------- AutoRP
    pcall(addTab, "AutoRP", function()
        if type(addLabel) == "function" then
            pcall(addLabel, "АвтоРП: сценарий отправляет реплики с задержками", 15, 15, 14, 300, 20)
            pcall(addLabel, "Запуск: кнопка ниже, консоль fw_rp <id> или хоткей", 15, 35, 12, 300, 20)
        end
        if type(addCheckbox) == "function" then
            pcall(addCheckbox, "Включить AutoRP", 15, 60, "FW_AUTORP_ENABLED",
                "без галки сценарий не запускается")
        end
        if type(addSlider) == "function" then
            pcall(addSlider, "Скорость (множитель пауз)", 15, 95, 0.5, 3, "FW_AUTORP_SPEED")
        end
        if type(addCombo) == "function" then
            pcall(addCombo, 15, 135, "FW_AUTORP_KEYSEQ", { "arrest", "crime" }, "Сценарий на хоткей")
        end
        if type(addBinder) == "function" then
            pcall(addBinder, "Хоткей запуска", 15, 170, "FW_AUTORP_KEY")
        end
        if type(addButton) == "function" then
            pcall(addButton, "▶ Арест (Лицом к стене, раз, два, три)", 15, 210, function()
                bump("FW_AUTORP_TRG", "FW_AUTORP_SEQ", "arrest")
            end)
            pcall(addButton, "▶ Покушение (Стоять! Полиция)", 15, 245, function()
                bump("FW_AUTORP_TRG", "FW_AUTORP_SEQ", "crime")
            end)
        end
        if type(addLabel) == "function" then
            pcall(addLabel, "Свой: 0|Привет;2.5|Ответ (до 20 реплик, пауза 0–60с)", 15, 280, 12, 320, 20)
        end
        if type(addText) == "function" then
            pcall(addText, 15, 305, 300, function(text)
                config.set("FW_AUTORP_CUSTOM", tostring(text or ""))
            end)
        end
        if type(addButton) == "function" then
            pcall(addButton, "▶ Запустить свой сценарий", 15, 340, function()
                bump("FW_AUTORP_TRG", "FW_AUTORP_SEQ", "custom")
            end)
        end
    end)

    -- ---------------------------------------------------------------- NetDumper
    pcall(addTab, "NetDumper", function()
        if type(addLabel) == "function" then
            pcall(addLabel, "Дамп net-сообщений (входящие и исходящие)", 15, 15, 14, 300, 20)
            pcall(addLabel, "Лог: fableware/logs/netdump.txt (сброс пачкой с задержкой)", 15, 35, 12, 320, 20)
        end
        if type(addCheckbox) == "function" then
            pcall(addCheckbox, "Включить дамп", 15, 60, "FW_NETDUMP_ENABLED",
                "обёртки над net.Receive/net.Start + net.Read/Write")
        end
        if type(addSlider) == "function" then
            pcall(addSlider, "Задержка сброса, сек", 15, 95, 1, 10, "FW_NETDUMP_FLUSH")
        end
        if type(addLabel) == "function" then
            pcall(addLabel, "Фильтр по имени сообщения:", 15, 130, 12, 220, 20)
        end
        if type(addText) == "function" then
            pcall(addText, 15, 150, 220, function(text)
                config.set("FW_NETDUMP_FILTER", tostring(text or ""))
            end)
        end
        if type(addButton) == "function" then
            pcall(addButton, "Очистить лог", 15, 190, function()
                bump("FW_NETDUMP_CMD")
            end)
        end
    end)

    -- ------------------------------------------------------------------ ChatLog
    pcall(addTab, "ChatLog", function()
        if type(addLabel) == "function" then
            pcall(addLabel, "Лог всего чата с таймстампами", 15, 15, 14, 300, 20)
            pcall(addLabel, "Лог: fableware/logs/chatlog_<дата>.txt", 15, 35, 12, 300, 20)
        end
        if type(addCheckbox) == "function" then
            pcall(addCheckbox, "Включить лог чата", 15, 60, "FW_CHATLOG_ENABLED",
                "пишет сообщения всех игроков, включая свои")
        end
        if type(addButton) == "function" then
            pcall(addButton, "Очистить лог", 15, 95, function()
                bump("FW_CHATLOG_CMD")
            end)
        end
    end)

    return true
end

return M
