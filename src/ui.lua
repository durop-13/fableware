-- src/ui.lua — обычный Derma, работает в клиентской песочнице
local M = {}

local frame

function M.toggle()
    if IsValid(frame) then
        frame:SetVisible(not frame:IsVisible())
        return
    end

    frame = vgui.Create("DFrame")
    frame:SetSize(320, 200)
    frame:Center()
    frame:SetTitle("Fableware")
    frame:MakePopup()

    local label = vgui.Create("DLabel", frame)
    label:Dock(TOP)
    label:DockMargin(8, 8, 8, 0)
    label:SetText("Каркас UI: замените содержимым")
end

return M
