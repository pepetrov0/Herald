-- ElvUI skin for Herald. Loaded after UI.lua; does nothing without ElvUI.
if not ElvUI then return end

local E = unpack(ElvUI)
local S = E and E:GetModule("Skins", true)
if not S then return end

Herald = Herald or {}

-- kind is one of "window", "panel", "button", "check", "dropdown", "edit", "scroll"
function Herald.Skin(kind, a, b)
    if kind == "window" then -- a = frame, b = close button
        a:SetTemplate("Transparent")
        if a.header then a.header:Hide() end
        if a.title then
            a.title:ClearAllPoints()
            a.title:SetPoint("TOP", a, "TOP", 0, -10)
        end
        S:HandleCloseButton(b)
    elseif kind == "panel" then -- a = plain inner frame
        a:SetTemplate("Transparent")
    elseif kind == "button" then -- a = UIPanelButtonTemplate button
        S:HandleButton(a)
    elseif kind == "check" then -- a = UICheckButtonTemplate checkbox
        S:HandleCheckBox(a)
    elseif kind == "dropdown" then -- a = UIDropDownMenuTemplate dropdown, b = width
        S:HandleDropDownBox(a, b)
    elseif kind == "edit" then -- a = InputBoxTemplate edit box
        S:HandleEditBox(a)
    elseif kind == "scroll" then -- a = scroll bar slider
        if a then S:HandleScrollBar(a) end
    end
end
