local _, ns = ...
local UI = {}
ns.UI = UI

function UI.ClassColorText(text, class)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then
        return ("|cff%02x%02x%02x%s|r"):format(color.r * 255, color.g * 255, color.b * 255, text or "")
    end
    return text or ""
end

local factionIcons = {
    Alliance = "|TInterface\\TargetingFrame\\UI-PVP-Alliance:14:14|t ",
    Horde = "|TInterface\\TargetingFrame\\UI-PVP-Horde:14:14|t ",
}

function UI.FactionIconText(text, faction)
    return (factionIcons[faction] or "") .. (text or "")
end

function UI.Panel(parent, width, height)
    local widget = CreateFrame("Frame", nil, parent or UIParent, "BackdropTemplate")
    widget:SetSize(width, height)
    widget:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    widget:SetBackdropColor(0.025, 0.032, 0.045, 0.98)
    widget:SetBackdropBorderColor(0.30, 0.25, 0.16, 1)
    widget:EnableMouse(true)
    return widget
end

function UI.Text(parent, x, y, width, value, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", x, -y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetText(value or "")
    return label
end

function UI.Title(parent, x, y, width, value)
    local label = UI.Text(parent, x, y, width, "|cfff5d89a" .. value .. "|r", "GameFontNormalLarge")
    return label
end

local function setButtonStyle(widget)
    if widget.active then
        widget:SetBackdropColor(0.13, 0.105, 0.065, 1)
        widget:SetBackdropBorderColor(0.82, 0.63, 0.30, 1)
    elseif widget.checked then
        widget:SetBackdropColor(0.07, 0.105, 0.085, 1)
        widget:SetBackdropBorderColor(0.22, 0.58, 0.36, 1)
    elseif widget.hovered then
        widget:SetBackdropColor(math.min(widget.classR * 1.35 + 0.04, 1),
            math.min(widget.classG * 1.35 + 0.04, 1), math.min(widget.classB * 1.35 + 0.04, 1), 1)
        widget:SetBackdropBorderColor(0.68, 0.52, 0.25, 1)
    else
        widget:SetBackdropColor(widget.classR, widget.classG, widget.classB, 0.98)
        widget:SetBackdropBorderColor(0.24, 0.27, 0.31, 1)
    end
end

function UI.Button(parent, x, y, width, caption, click)
    local widget = CreateFrame("Button", nil, parent, "BackdropTemplate")
    widget.classR, widget.classG, widget.classB = 0.055, 0.067, 0.082
    widget:SetSize(width, 25)
    widget:SetPoint("TOPLEFT", x, -y)
    widget:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    setButtonStyle(widget)
    local label = widget:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER")
    label:SetJustifyH("CENTER")
    widget.SetText = function(self, value)
        self.text = value or ""
        label:SetText(value or "")
    end
    widget.GetText = function() return label:GetText() end
    widget:SetText(caption or "")
    function widget:SetActive(active)
        self.active = not not active
        setButtonStyle(self)
    end
    function widget:SetClass(class)
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if color then
            self.classR, self.classG, self.classB = color.r * 0.34, color.g * 0.34, color.b * 0.34
        else
            self.classR, self.classG, self.classB = 0.055, 0.067, 0.082
        end
        setButtonStyle(self)
    end
    widget:SetScript("OnEnter", function()
        widget.hovered = true
        setButtonStyle(widget)
    end)
    widget:SetScript("OnLeave", function()
        widget.hovered = false
        setButtonStyle(widget)
    end)
    widget:SetScript("OnClick", click)
    return widget
end

function UI.Toggle(parent, x, y, width, caption, click)
    local widget = UI.Button(parent, x, y, width, "", click)
    widget.caption = caption
    function widget:SetChecked(checked)
        self.checked = not not checked
        self:SetText((self.checked and "|cff5ad27a[X]|r  " or "|cff8a8f93[ ]|r  ") .. self.caption)
        setButtonStyle(self)
    end
    widget:SetChecked(false)
    return widget
end

function UI.Edit(parent, x, y, width, maxLetters)
    local widget = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    widget:SetPoint("TOPLEFT", x, -y)
    widget:SetSize(width, 24)
    widget:SetAutoFocus(false)
    widget:SetMaxLetters(maxLetters)
    widget:SetScript("OnEscapePressed", widget.ClearFocus)
    return widget
end

function UI.Scroll(parent, x, y, width, height)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, -y)
    scroll:SetSize(width, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, height)
    scroll:SetScrollChild(content)
    local label = UI.Text(content, 0, 0, width, "")
    local oldText, oldKey
    function scroll:SetBody(value, key)
        if oldText == value and oldKey == key then return end
        if oldKey ~= key then self:SetVerticalScroll(0) end
        oldText, oldKey = value, key
        label:SetText(value)
        content:SetHeight(math.max(height, label:GetStringHeight() + 8))
    end
    return scroll
end

function UI.Note(parent, x, y, width, height, maxLetters)
    local border = UI.Panel(parent, width + 14, height + 12)
    border:SetPoint("TOPLEFT", x - 7, -y + 6)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, -y)
    scroll:SetSize(width - 22, height)
    local editor = CreateFrame("EditBox", nil, scroll)
    editor:SetMultiLine(true)
    editor:SetAutoFocus(false)
    editor:SetMaxLetters(maxLetters)
    editor:SetFontObject("GameFontHighlight")
    editor:SetWidth(width - 24)
    editor:SetHeight(height)
    local measure = UI.Text(scroll, 0, 0, width - 24, "")
    measure:Hide()
    editor:SetScript("OnEscapePressed", editor.ClearFocus)
    editor:SetScript("OnTextChanged", function(self)
        measure:SetText(self:GetText())
        self:SetHeight(math.max(height, measure:GetStringHeight() + 16))
    end)
    scroll:SetScrollChild(editor)
    return {
        editor = editor,
        SetShown = function(_, shown) border:SetShown(shown); scroll:SetShown(shown) end,
    }
end

function UI.Close(parent)
    local close = CreateFrame("Button", nil, parent, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() parent:Hide() end)
end

local confirmPopup
function UI.Confirm(message, action)
    if not confirmPopup then
        confirmPopup = UI.Panel(UIParent, 440, 175)
        confirmPopup:SetPoint("CENTER")
        confirmPopup:SetFrameStrata("FULLSCREEN_DIALOG")
        confirmPopup.body = UI.Text(confirmPopup, 18, 18, 404, "")
        UI.Button(confirmPopup, 18, 135, 190, ns.L.confirmDelete, function()
            local callback = confirmPopup.action
            confirmPopup.action = nil
            confirmPopup:Hide()
            if callback then callback() end
        end)
        UI.Button(confirmPopup, 230, 135, 190, ns.L.cancel, function()
            confirmPopup.action = nil
            confirmPopup:Hide()
        end)
    end
    confirmPopup.body:SetText(message)
    confirmPopup.action = action
    confirmPopup:Show()
end

local exportFrame
function ns.ShowExport(guid)
    local value, reason = ns.ExportCSV(guid)
    if not value then ns.Notify(reason); return end
    if not exportFrame then
        exportFrame = UI.Panel(UIParent, 780, 530)
        exportFrame:SetPoint("CENTER")
        exportFrame:SetFrameStrata("FULLSCREEN_DIALOG")
        UI.Close(exportFrame)
        UI.Text(exportFrame, 18, 18, 720, ns.L.exportTitle, "GameFontNormalLarge")
        UI.Text(exportFrame, 18, 50, 720, ns.L.exportHint)
        exportFrame.note = UI.Note(exportFrame, 24, 98, 720, 398, 0)
    end
    exportFrame:Show()
    exportFrame.note.editor:SetText(value)
    exportFrame.note.editor:SetFocus()
    exportFrame.note.editor:HighlightText()
end
