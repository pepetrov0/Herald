-- ElvUI skin for Herald. Loaded after UI.lua; does nothing without ElvUI.
if not ElvUI then return end

local E = unpack(ElvUI)
local S = E and E:GetModule("Skins", true)
if not S then return end

Herald = Herald or {}

-- kind is one of "window", "tab", "plate", "slot", "page", "button", "check", "dropdown"
function Herald.Skin(kind, a, b)
    if kind == "window" then -- a = frame, b = close button
        for _, t in ipairs(a.art) do t:Hide() end -- the spellbook
        a:SetTemplate("Transparent")
        S:HandleCloseButton(b)
    elseif kind == "tab" then -- a = side tab
        a.back:Hide()
        a:SetTemplate("Default")
        a:StyleButton() -- flat hover and selected highlights
        a.icon:ClearAllPoints()
        a.icon:SetInside(a)
    elseif kind == "plate" then -- a = filler texture behind the side tabs
        local r, g, bl = unpack(E.media.bordercolor)
        a:SetTexture(r, g, bl, 1)
    elseif kind == "slot" then -- a = spell button, skinned like ElvUI's spellbook
        a:CreateBackdrop("Default", true)
        a.icon:SetTexCoord(unpack(E.TexCoords))
        a.hl:SetTexture(1, 1, 1, 0.3) -- flat, as on ElvUI's spellbook
        a.hl:SetBlendMode("BLEND")
    elseif kind == "page" then -- a = page arrow, b = "left" or "right"
        S:HandleNextPrevButton(a, b, nil, true)
    elseif kind == "button" then -- a = UIPanelButtonTemplate button
        S:HandleButton(a)
    elseif kind == "check" then -- a = UICheckButtonTemplate checkbox
        S:HandleCheckBox(a)
    elseif kind == "dropdown" then -- a = UIDropDownMenuTemplate dropdown, b = width
        S:HandleDropDownBox(a, b)
    end
end
