--[[
    Xius Chat — Messenger window
    Reuses XiusCore theme helpers, SearchBoxTemplate, and Blizzard panel buttons.
]]

local addonName, rootNS = ...
rootNS.Chat = rootNS.Chat or {}
local ns = rootNS.Chat

local UI = ns.UI
local Fn = ns.Fn
local History = ns.History
local Channels = ns.Channels
local State = ns.State

local type = type
local pairs = pairs
local pcall = pcall
local tostring = tostring
local tonumber = tonumber
local max = math.max
local min = math.min
local CreateFrame = CreateFrame
local UIParent = UIParent
local GameTooltip = GameTooltip
local hooksecurefunc = hooksecurefunc

local C = {
    WHITE = "Interface\\Buttons\\WHITE8X8",
    GOLD_BORDER = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    ROW_H = 28,
    LINE_H = 16,
    SIDE_W = 236,
    TAB_H = 26,
    TITLE_TOP = 2,
    HEADER_H = 24,
    INSET = 8,
    SPLIT_GAP = 6,
    INPUT_H = 26,
    WIN_W = 720,
    WIN_H = 480,
    MIN_W = 520,
    MIN_H = 360,
    MAX_W = 1100,
    MAX_H = 800,
    CONVO_H = 28,
    LAUNCHER_SIZE = 32,
    CHAN_HEAD_H = 20,
    SIDE_LIST_TOP = 58,
    FOOTER_H = 36,
    LAUNCHER_TEX = "Interface\\AddOns\\XiusLFG\\Media\\chat_launcher",
    BADGE_CIRCLE = "Interface\\AddOns\\XiusLFG\\Media\\badge_circle",
    BADGE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
    -- XiusCore Blizzard Modern: WHITE8X8 charcoal, never DialogBox parchment.
    OUTER_R = 0.06, OUTER_G = 0.06, OUTER_B = 0.08, OUTER_A = 0.94,
    SIDE_R = 0.05, SIDE_G = 0.05, SIDE_B = 0.06, SIDE_A = 0.96,
    INNER_R = 0.04, INNER_G = 0.04, INNER_B = 0.05, INNER_A = 0.96,
    HEADER_R = 0.07, HEADER_G = 0.06, HEADER_B = 0.06, HEADER_A = 0.98,
    INSET_R = 0.03, INSET_G = 0.03, INSET_B = 0.04, INSET_A = 0.98,
    CARD_R = 0.06, CARD_G = 0.06, CARD_B = 0.08, CARD_A = 0.94,
    FOOTER_R = 0.05, FOOTER_G = 0.05, FOOTER_B = 0.06, FOOTER_A = 0.96,
    BORDER_R = 0.45, BORDER_G = 0.36, BORDER_B = 0.18, BORDER_A = 0.85,
    HAIR_R = 0.45, HAIR_G = 0.35, HAIR_B = 0.16, HAIR_A = 0.85,
    SLATE_R = 0.29, SLATE_G = 0.29, SLATE_B = 0.31, SLATE_A = 0.95,
    GOLD_R = 1, GOLD_G = 209 / 255, GOLD_B = 0,
    HINT_R = 0.50, HINT_G = 0.50, HINT_B = 0.50,
    BADGE_R = 0.72, BADGE_G = 0.12, BADGE_B = 0.12,
    WASH_R = 0.22, WASH_G = 0.18, WASH_B = 0.08, WASH_A = 0.55,
}
local H = {}

local frame
local launcher
local menu
local refs = {
    rows = {},
    lines = {},
    checks = {},
    tabs = {},
}

local function SettingsLib()
    return _G.XiusCoreSettingsLib or _G.XiusUISettingsLib
end

local function Media()
    local core = _G.XiusCore or _G.XiusUI
    return core and core.Media or nil
end

local function Paint(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a or 1)
    else
        tex:SetTexture(C.WHITE)
        tex:SetVertexColor(r, g, b, a or 1)
    end
end

local function MakeTex(parent, layer, r, g, b, a)
    local media = Media()
    if media and media.Solid then
        return media:Solid(parent, layer or "BACKGROUND", r, g, b, a)
    end
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    Paint(tex, r, g, b, a)
    return tex
end

local function Label(parent, font, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetJustifyH("LEFT")
    return fs
end

local function TryFrame(frameType, name, parent, templates)
    for i = 1, #templates do
        local created
        local ok = pcall(function()
            created = CreateFrame(frameType, name, parent, templates[i])
        end)
        if ok and created then
            return created, templates[i]
        end
    end
    return CreateFrame(frameType, name, parent), nil
end

local function HideNativeFill(target)
    if not target then
        return
    end
    if target.Bg and target.Bg.SetAlpha then
        target.Bg:SetAlpha(0)
    end
    if target.Background and target.Background.SetAlpha then
        target.Background:SetAlpha(0)
    end
    if target._xiusModernBg then
        target._xiusModernBg:Hide()
    end
    if target._xiusBg then
        target._xiusBg:Hide()
    end
end

local function Skin(target, role, alpha)
    -- Context menus still use XiusCore modern theme, then a WHITE8X8 charcoal fill
    -- so Media.backdrop / DialogBox parchment never tints the menu brown.
    if not target then
        return
    end
    local lib = SettingsLib()
    if lib and lib.ApplyTheme then
        pcall(lib.ApplyTheme, lib, target, role or "compact", alpha)
    end
    HideNativeFill(target)
    if target.SetBackdrop then
        pcall(target.SetBackdrop, target, {
            bgFile = C.WHITE,
            edgeFile = nil,
            tile = false,
            insets = { left = 0, right = 0, top = 0, bottom = 0 },
        })
    end
    if target.SetBackdropColor then
        target:SetBackdropColor(C.OUTER_R, C.OUTER_G, C.OUTER_B, alpha or 0.94)
    end
end

local function ForceDarkFill(target, r, g, b, a, goldEdge)
    if not target then
        return
    end
    HideNativeFill(target)
    if target.SetBackdrop then
        pcall(target.SetBackdrop, target, {
            bgFile = C.WHITE,
            edgeFile = goldEdge and C.GOLD_BORDER or nil,
            tile = goldEdge and true or false,
            tileSize = 32,
            edgeSize = goldEdge and 32 or 1,
            insets = { left = goldEdge and 8 or 0, right = goldEdge and 8 or 0, top = goldEdge and 8 or 0, bottom = goldEdge and 8 or 0 },
        })
    end
    if target.SetBackdropColor then
        target:SetBackdropColor(r, g, b, a)
    end
    if target.SetBackdropBorderColor then
        target:SetBackdropBorderColor(1, 1, 1, goldEdge and 1 or 0)
    end
    local fill = target._xiusChatFill
    if not fill then
        fill = target:CreateTexture(nil, "BACKGROUND", nil, -6)
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        target._xiusChatFill = fill
    end
    fill:SetTexture(C.WHITE)
    fill:SetVertexColor(r, g, b, a)
    fill:Show()
end

local function PaintPanel(target, role, r, g, b, a)
    -- WHITE8X8 charcoal only. DialogBox-Background multiplied by a dark vertex
    -- color is what turned the inner panes muddy olive-brown.
    local goldEdge = role == "dialog" and not (target and target._xiusNativeChrome)
    ForceDarkFill(target, r, g, b, a, goldEdge)
end

local function Hairline(parent, vertical)
    local line = MakeTex(parent, "ARTWORK", C.HAIR_R, C.HAIR_G, C.HAIR_B, C.HAIR_A)
    if vertical then
        line:SetWidth(1)
    else
        line:SetHeight(1)
    end
    return line
end

local function ResolveCloseButton(host)
    if not host then
        return nil
    end
    return host.CloseButton
        or host.closeBtn
        or host.Close
        or (host.CloseButtonNineSlice and host.CloseButtonNineSlice.Button)
        or (host.TitleContainer and host.TitleContainer.CloseButton)
end

local function HideNativeCloses(host)
    -- Kept for title-text cleanup only. The SettingsFrameTemplate close button stays.
    if not host then
        return
    end
    if host.TitleText then
        host.TitleText:Hide()
    end
    if host.TitleContainer and host.TitleContainer.TitleText then
        host.TitleContainer.TitleText:Hide()
    end
end

local function StripSearchChrome(box)
    if not box then
        return
    end
    local names = { "Left", "Right", "Middle", "LeftTexture", "MiddleTexture", "RightTexture" }
    for i = 1, #names do
        local tex = box[names[i]]
        if tex then
            if tex.Hide then
                tex:Hide()
            end
            if tex.SetAlpha then
                tex:SetAlpha(0)
            end
        end
    end
    if box.GetRegions then
        local regions = { box:GetRegions() }
        for i = 1, #regions do
            local region = regions[i]
            if region and region ~= box.searchIcon and region.IsObjectType and region:IsObjectType("Texture") then
                local path = region.GetTexture and region:GetTexture()
                if type(path) == "string" and (path:find("SearchBox") or path:find("Common%-Input%-Border") or path:find("UI%-InputBox")) then
                    region:Hide()
                    if region.SetAlpha then
                        region:SetAlpha(0)
                    end
                end
            end
        end
    end
end

local function FormatWhen(stamp)
    if type(stamp) ~= "number" then
        return ""
    end
    local now = _G.time and _G.time() or stamp
    if now - stamp < 60 then
        return "now"
    end
    if _G.date then
        if _G.date("%Y-%m-%d", stamp) == _G.date("%Y-%m-%d", now) then
            return _G.date("%H:%M", stamp)
        end
        return _G.date("%m/%d", stamp)
    end
    return ""
end

local function ThreadIcon(thread)
    if not thread then
        return "Interface\\Icons\\INV_Misc_Note_02"
    end
    if thread.kind == "bn" then
        return "Interface\\FriendsFrame\\Battlenet-Portrait"
    end
    if thread.kind == "whisper" then
        return "Interface\\Icons\\INV_Misc_Note_02"
    end
    local key = thread.channelKey or thread.chatType
    if key == "GUILD" or key == "OFFICER" then
        return "Interface\\Icons\\INV_Shirt_GuildTabard_01"
    end
    if key == "PARTY" or key == "RAID" or key == "INSTANCE_CHAT" or thread.tab == "groups" then
        return "Interface\\Icons\\INV_Misc_GroupNeedMore"
    end
    return "Interface\\Icons\\Spell_ChargePositive"
end

local function ApplyCircleMask(owner, tex)
    if not owner or not tex then
        return
    end
    if owner.CreateMaskTexture and tex.AddMaskTexture then
        local ok, mask = pcall(owner.CreateMaskTexture, owner)
        if ok and mask and mask.SetTexture then
            mask:SetAllPoints(tex)
            mask:SetTexture(C.BADGE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            pcall(tex.AddMaskTexture, tex, mask)
            return
        end
    end
    if tex.SetMask then
        pcall(tex.SetMask, tex, C.BADGE_MASK)
    end
end

local function MakeBadge(parent, size)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetSize(size, size)
    badge.ring = badge:CreateTexture(nil, "BACKGROUND")
    badge.ring:SetAllPoints()
    badge.ring:SetTexture(C.BADGE_CIRCLE)
    badge.ring:SetVertexColor(C.BORDER_R, C.BORDER_G, C.BORDER_B, 0.95)
    badge.fill = badge:CreateTexture(nil, "BORDER")
    badge.fill:SetPoint("TOPLEFT", 1, -1)
    badge.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    badge.fill:SetTexture(C.BADGE_CIRCLE)
    badge.fill:SetVertexColor(C.BADGE_R, C.BADGE_G, C.BADGE_B, 0.98)
    ApplyCircleMask(badge, badge.ring)
    ApplyCircleMask(badge, badge.fill)
    badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge.text:SetPoint("CENTER", 0, 0)
    badge.text:SetJustifyH("CENTER")
    local font = _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    badge.text:SetFont(font, size >= 16 and 10 or 9, "OUTLINE")
    badge.text:SetTextColor(1, 1, 1)
    badge:Hide()
    return badge
end

local function SetBadgeCount(badge, count)
    if not badge then
        return
    end
    count = count or 0
    if count > 0 then
        badge.text:SetText(count > 99 and "99+" or tostring(count))
        badge:Show()
    else
        badge:Hide()
    end
end

local function CompactButton(parent, text, w, h)
    local btn = TryFrame("Button", nil, parent, { "UIPanelButtonTemplate" })
    btn:SetSize(w or 52, h or 20)
    if btn.SetText then
        btn:SetText(text or "")
    end
    btn.SetText = btn.SetText or function(self, value)
        if self.Text then
            self.Text:SetText(value or "")
        end
    end
    return btn
end

local function PanelButton(parent, text, w, h)
    local btn = TryFrame("Button", nil, parent, { "UIPanelButtonTemplate" })
    btn:SetSize(w or 72, h or 22)
    if btn.SetText then
        btn:SetText(text or "")
    end
    return btn
end

local function CharDB()
    return Fn.EnsureCharDB()
end

local function Settings()
    return Fn.Settings()
end

function UI.IsShown()
    return frame and frame:IsShown() and true or false
end

function UI.Hide()
    if frame then
        UI.SaveDraft()
        frame:Hide()
        UI.UpdateLauncher()
    end
end

local function ClampSize(w, h)
    w = tonumber(w) or C.WIN_W
    h = tonumber(h) or C.WIN_H
    if w < C.MIN_W then
        w = C.MIN_W
    elseif w > C.MAX_W then
        w = C.MAX_W
    end
    if h < C.MIN_H then
        h = C.MIN_H
    elseif h > C.MAX_H then
        h = C.MAX_H
    end
    local screenW = UIParent and UIParent.GetWidth and UIParent:GetWidth()
    local screenH = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if type(screenW) == "number" and screenW > 0 and w > screenW then
        w = max(C.MIN_W, screenW)
    end
    if type(screenH) == "number" and screenH > 0 and h > screenH then
        h = max(C.MIN_H, screenH)
    end
    return w, h
end

local function SaveSize()
    if not frame then
        return
    end
    local db = Fn.EnsureAccountDB()
    local w, h = ClampSize(frame:GetWidth(), frame:GetHeight())
    db.windowWidth = w
    db.windowHeight = h
end

local function SavePos()
    if not frame then
        return
    end
    local point, _, rel, x, y = frame:GetPoint(1)
    local w, h = ClampSize(frame:GetWidth(), frame:GetHeight())
    CharDB().pos = {
        point = point,
        rel = rel,
        x = x,
        y = y,
        w = w,
        h = h,
    }
    SaveSize()
end

local function RestorePos()
    local pos = CharDB().pos
    local db = Fn.EnsureAccountDB()
    local w, h = ClampSize(db.windowWidth or (pos and pos.w) or C.WIN_W, db.windowHeight or (pos and pos.h) or C.WIN_H)
    frame:ClearAllPoints()
    if type(pos) == "table" and pos.point then
        frame:SetPoint(pos.point, UIParent, pos.rel or pos.point, pos.x or 0, pos.y or 0)
    else
        frame:SetPoint("CENTER")
    end
    frame:SetSize(w, h)
    db.windowWidth = w
    db.windowHeight = h
end

local function ReflowLayout()
    if not frame then
        return
    end
    if refs.logScroll and refs.logChild then
        local width = refs.logScroll:GetWidth()
        if type(width) == "number" and width > 0 then
            refs.logChild:SetWidth(width)
        end
    end
    if refs.sideScroll and refs.sideChild then
        local sideW = refs.sideScroll:GetWidth()
        if type(sideW) == "number" and sideW > 0 then
            refs.sideChild:SetWidth(sideW)
        end
    end
    if frame:IsShown() then
        UI.Refresh()
    end
end

local function QueueReflow()
    if State.reflowQueued then
        return
    end
    State.reflowQueued = true
    local function Go()
        State.reflowQueued = false
        ReflowLayout()
    end
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(0.05, Go)
    else
        Go()
    end
end

H.launcherHosts = setmetatable({}, { __mode = "k" })
H.launcherStrata = {
    HIGH = "DIALOG",
    DIALOG = "FULLSCREEN",
    FULLSCREEN = "FULLSCREEN_DIALOG",
    FULLSCREEN_DIALOG = "TOOLTIP",
    TOOLTIP = "TOOLTIP",
}

function H.WatchLauncherHost(host)
    if type(host) ~= "table" or not host.HookScript or H.launcherHosts[host] then
        return
    end
    H.launcherHosts[host] = true
    host:HookScript("OnShow", UI.UpdateLauncher)
    host:HookScript("OnHide", UI.UpdateLauncher)
end

function H.PositionedChatHost(host)
    host = Fn.Readable(host, "table")
    if not host then return nil end
    H.WatchLauncherHost(host)
    if not Fn.SafeCall(host.IsVisible or host.IsShown, host) then return nil end
    local left, bottom, width, height = Fn.SafeCall(host.GetRect, host)
    if Fn.Num(left) and Fn.Num(bottom) and (Fn.Num(width) or 0) > 0 and (Fn.Num(height) or 0) > 0 then
        return host
    end
end

local function ChatHost()
    local primary = H.PositionedChatHost(_G.ChatFrame1)
    local dock = Fn.Readable(_G.GENERAL_CHAT_DOCK, "table") or Fn.Readable(_G.GeneralDockManager, "table")
    local selected = dock and (Fn.SafeCall(_G.FCFDock_GetSelectedWindow, dock) or Fn.Readable(dock.selected))
    return H.PositionedChatHost(_G.SELECTED_CHAT_FRAME) or H.PositionedChatHost(selected)
        or primary or H.PositionedChatHost(_G.DEFAULT_CHAT_FRAME)
end

function H.AnchorLauncher(chat)
    if launcher.chatHost ~= chat then
        launcher:ClearAllPoints()
        launcher:SetPoint("TOPRIGHT", chat, "TOPRIGHT", -22, -6)
        launcher.chatHost = chat
    end
    local strata = H.launcherStrata[Fn.Readable(Fn.SafeCall(chat.GetFrameStrata, chat), "string")] or "HIGH"
    if launcher:GetFrameStrata() ~= strata then
        launcher:SetFrameStrata(strata)
    end
    local chatLevel = Fn.SafeCall(chat.GetFrameLevel, chat)
    local level = (Fn.Num(chatLevel) or 1) + 8
    local scroll = Fn.Readable(chat.ScrollBar, "table") or Fn.Readable(_G.ChatFrame1ScrollBar, "table")
    if scroll then
        local scrollLevel = Fn.SafeCall(scroll.GetFrameLevel, scroll)
        level = max(level, (Fn.Num(scrollLevel) or 1) + 2)
    end
    if launcher:GetFrameLevel() ~= level then
        launcher:SetFrameLevel(level)
    end
end

local function CurrentTab()
    return CharDB().tab or "whispers"
end

local function SetTab(tab)
    if CurrentTab() ~= tab then
        UI.SaveDraft()
        CharDB().selected = nil
        State.selected = nil
        if refs.input then
            refs.input:SetText("")
            refs.input:ClearFocus()
        end
        if refs.inputHint then
            refs.inputHint:Show()
        end
    end
    CharDB().tab = tab
    State.tab = tab
    if refs.picker then
        refs.picker:SetShown(tab == "channels" and refs.pickerWanted)
    end
    UI.Refresh()
end

local function SelectThread(id)
    UI.SaveDraft()
    CharDB().selected = id
    State.selected = id
    if id then
        History.ClearUnread(id)
    end
    if refs.input then
        refs.input:SetText(History.GetDraft(id) or "")
        if refs.inputHint then
            refs.inputHint:SetShown((refs.input:GetText() or "") == "")
        end
    end
    UI.Refresh()
end

function UI.SaveDraft()
    if refs.input and State.selected then
        History.SetDraft(State.selected, refs.input:GetText() or "")
    end
end

local function OnlineFor(thread)
    if not thread then
        return nil
    end
    if thread.kind == "bn" and thread.bnetID and _G.C_BattleNet and _G.C_BattleNet.GetFriendAccountInfo then
        local ok, info = pcall(_G.C_BattleNet.GetFriendAccountInfo, thread.bnetID)
        if ok and type(info) == "table" then
            return info.gameAccountInfo and true or false
        end
    end
    if thread.kind ~= "whisper" then
        return nil
    end
    local want = Fn.ShortName(thread.name)
    if not want then
        return false
    end
    if _G.C_FriendList and _G.C_FriendList.GetNumFriends and _G.C_FriendList.GetFriendInfoByIndex then
        local count = Fn.SafeCall(_G.C_FriendList.GetNumFriends) or 0
        for i = 1, count do
            local ok, info = pcall(_G.C_FriendList.GetFriendInfoByIndex, i)
            if ok and type(info) == "table" and Fn.ShortName(info.name) == want then
                return info.connected and true or false
            end
        end
    elseif _G.GetNumFriends and _G.GetFriendInfo then
        local count = Fn.SafeCall(_G.GetNumFriends) or 0
        for i = 1, count do
            local name, _, _, _, connected = Fn.SafeCall(_G.GetFriendInfo, i)
            if Fn.ShortName(name) == want then
                return connected and true or false
            end
        end
    end
    return false
end

local function HideMenu()
    if menu then
        menu:Hide()
    end
end

local function ShowMenu(anchor, items)
    if not menu then
        menu = CreateFrame("Frame", "XiusChatContextMenu", UIParent, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetSize(148, 80)
        Skin(menu, "compact", 0.94)
        menu.buttons = {}
        menu:SetScript("OnLeave", function(self)
            if not self:IsMouseOver() then
                self:Hide()
            end
        end)
    end
    for i = 1, #menu.buttons do
        menu.buttons[i]:Hide()
    end
    local y = -4
    for i = 1, #items do
        local btn = menu.buttons[i]
        if not btn then
            btn = PanelButton(menu, "", 140, 20)
            menu.buttons[i] = btn
        end
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 4, y)
        btn:SetText(items[i].text)
        btn:SetScript("OnClick", function()
            HideMenu()
            if items[i].click then
                items[i].click()
            end
        end)
        btn:Show()
        y = y - 22
    end
    menu:SetHeight(8 + (#items * 22))
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, 0)
    menu:Show()
end

local function HandleLink(link, text, button)
    if not link then
        return
    end
    if _G.IsModifiedClick and _G.IsModifiedClick() and refs.input then
        if _G.ChatEdit_InsertLink and _G.ChatEdit_InsertLink(text or link) then
            return
        end
        refs.input:Insert(text or link)
        refs.input:SetFocus()
        return
    end
    if button == "LeftButton" and _G.IsModifiedClick and _G.HandleModifiedItemClick and _G.HandleModifiedItemClick(link) then
        return
    end
    if _G.SetItemRef then
        pcall(_G.SetItemRef, link, text, button)
    end
end

local function AcquireRow(index)
    local row = refs.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, refs.sideChild)
    row:SetHeight(C.ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = MakeTex(row, "BACKGROUND", 0.08, 0.08, 0.09, 0.0)
    bg:SetAllPoints()
    row.bg = bg
    row.hover = MakeTex(row, "HIGHLIGHT", 1, 1, 1, 0.06)
    row.hover:SetAllPoints()
    row.accent = MakeTex(row, "ARTWORK", C.GOLD_R, C.GOLD_G, C.GOLD_B, 1)
    row.accent:SetWidth(2)
    row.accent:SetPoint("TOPLEFT", 0, -2)
    row.accent:SetPoint("BOTTOMLEFT", 0, 2)
    row.accent:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.dot = MakeTex(row, "OVERLAY", 0.3, 0.3, 0.3, 1)
    row.dot:SetSize(6, 6)
    row.dot:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 1, -1)
    row.badge = MakeBadge(row, 16)
    row.badge:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.name = Label(row, "GameFontHighlight", 1, 1, 1)
    row.name:SetWordWrap(false)
    if row.name.SetMaxLines then
        row.name:SetMaxLines(1)
    end
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    refs.rows[index] = row
    return row
end

local function LayoutRowName(row, badgeShown)
    if not row or not row.name then
        return
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    if badgeShown and row.badge then
        row.name:SetPoint("RIGHT", row.badge, "LEFT", -6, 0)
    else
        row.name:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    end
    row.name:SetWordWrap(false)
    if row.name.SetMaxLines then
        row.name:SetMaxLines(1)
    end
end

local function AcquireLine(index)
    local line = refs.lines[index]
    if line then
        return line
    end
    line = CreateFrame("Button", nil, refs.logChild)
    line:SetHeight(C.LINE_H)
    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    line.card = MakeTex(line, "BACKGROUND", C.CARD_R, C.CARD_G, C.CARD_B, C.CARD_A)
    line.card:SetPoint("TOPLEFT", 4, 0)
    line.card:SetPoint("BOTTOMRIGHT", -4, 0)
    line.edgeT = Hairline(line, false)
    line.edgeT:SetPoint("TOPLEFT", line.card, "TOPLEFT", 0, 0)
    line.edgeT:SetPoint("TOPRIGHT", line.card, "TOPRIGHT", 0, 0)
    line.edgeB = Hairline(line, false)
    line.edgeB:SetPoint("BOTTOMLEFT", line.card, "BOTTOMLEFT", 0, 0)
    line.edgeB:SetPoint("BOTTOMRIGHT", line.card, "BOTTOMRIGHT", 0, 0)
    line.edgeL = Hairline(line, true)
    line.edgeL:SetPoint("TOPLEFT", line.card, "TOPLEFT", 0, 0)
    line.edgeL:SetPoint("BOTTOMLEFT", line.card, "BOTTOMLEFT", 0, 0)
    line.edgeR = Hairline(line, true)
    line.edgeR:SetPoint("TOPRIGHT", line.card, "TOPRIGHT", 0, 0)
    line.edgeR:SetPoint("BOTTOMRIGHT", line.card, "BOTTOMRIGHT", 0, 0)
    line.name = Label(line, "GameFontNormal", 1, 1, 1)
    line.name:SetPoint("TOPLEFT", 12, -5)
    line.stamp = Label(line, "GameFontDisableSmall", C.HINT_R, C.HINT_G, C.HINT_B)
    line.stamp:SetPoint("LEFT", line.name, "RIGHT", 8, 0)
    line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    line.text:SetPoint("TOPLEFT", 12, -20)
    line.text:SetPoint("RIGHT", -12, 0)
    line.text:SetJustifyH("LEFT")
    line.text:SetWordWrap(true)
    if line.SetHyperlinksEnabled then
        line:SetHyperlinksEnabled(true)
    end
    line:SetScript("OnHyperlinkClick", function(_, link, text, button)
        HandleLink(link, text, button)
    end)
    line:SetScript("OnHyperlinkEnter", function(self, link)
        if GameTooltip and link then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            if GameTooltip.SetHyperlink then
                pcall(GameTooltip.SetHyperlink, GameTooltip, link)
            end
            GameTooltip:Show()
        end
    end)
    line:SetScript("OnHyperlinkLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    refs.lines[index] = line
    return line
end

function UI.UpdateLauncher()
    if Fn.InCombatLocked() then
        State.pendingLauncherUpdate = true
        State.launcherStatus = "waiting for combat to end"
        return
    end
    State.pendingLauncherUpdate = nil
    local enabled = Fn.IsEnabled() and Settings().floating ~= false
    local chat = enabled and ChatHost()
    if not chat then
        State.launcherStatus = enabled and "waiting for visible, positioned chat" or "disabled in settings"
        if launcher then launcher:Hide() end
        return
    end
    if not launcher then H.CreateLauncher() end
    H.AnchorLauncher(chat)
    local unread = History.TotalUnread and History.TotalUnread() or 0
    SetBadgeCount(launcher.badge, unread)
    launcher:Show()
    State.launcherStatus = "shown"
end

function UI.PrintLauncherStatus()
    Fn.Print("Corner button exists=" .. tostring(launcher ~= nil) .. " (" .. (State.launcherStatus or "pending") .. ")")
    if not launcher then return end
    local point, relative, relativePoint, x, y = Fn.SafeCall(launcher.GetPoint, launcher, 1)
    local anchor = relative and Fn.SafeCall(relative.GetName, relative)
    Fn.Print(string.format("IsShown=%s IsVisible=%s alpha=%s strata=%s level=%s size=%sx%s",
        tostring(Fn.SafeCall(launcher.IsShown, launcher)), tostring(Fn.SafeCall(launcher.IsVisible, launcher)),
        tostring(Fn.SafeCall(launcher.GetAlpha, launcher)), tostring(Fn.SafeCall(launcher.GetFrameStrata, launcher)),
        tostring(Fn.SafeCall(launcher.GetFrameLevel, launcher)), tostring(Fn.SafeCall(launcher.GetWidth, launcher)),
        tostring(Fn.SafeCall(launcher.GetHeight, launcher))))
    Fn.Print(string.format("anchor=%s %s %s (%s, %s)", tostring(point), tostring(anchor), tostring(relativePoint), tostring(x), tostring(y)))
end

local function RefreshTabs()
    local current = CurrentTab()
    local names = { whispers = "Whispers", groups = "Groups", channels = "Channels" }
    for id, tab in pairs(refs.tabs) do
        local unread = History.TabUnread(id)
        tab.label:SetText(names[id] or id)
        SetBadgeCount(tab.badge, unread)
        if id == current then
            Paint(tab.bg, 0.14, 0.12, 0.08, 0.96)
            tab.label:SetTextColor(1, 0.82, 0)
            if tab.underline then
                tab.underline:Show()
            end
        else
            Paint(tab.bg, 0.07, 0.07, 0.08, 0.92)
            tab.label:SetTextColor(0.78, 0.78, 0.80)
            if tab.underline then
                tab.underline:Hide()
            end
        end
    end
end

local function RefreshSidebar()
    local tab = CurrentTab()
    local query = refs.search and refs.search:GetText() or ""
    if tab == "groups" then
        Channels.EnsureGroupThreads()
    end
    if tab == "channels" then
        local map = Fn.WatchedMap()
        for key, on in pairs(map) do
            if on then
                Channels.EnsureThread(key)
            end
        end
    end
    local list = History.SortedThreads(tab, query)
    local selected = State.selected or CharDB().selected
    local y = 0
    for i = 1, #list do
        local thread = list[i]
        local row = AcquireRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", refs.sideChild, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", refs.sideChild, "TOPRIGHT", 0, -y)
        row.threadId = thread.id
        row.name:SetText(thread.name or thread.id)
        if row.icon then
            row.icon:SetTexture(ThreadIcon(thread))
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        local unread = History.Unread(thread.id)
        if thread.busy then
            unread = History.UrgentUnread(thread.id)
        end
        SetBadgeCount(row.badge, unread)
        LayoutRowName(row, unread and unread > 0)
        local online = OnlineFor(thread)
        if online == true then
            Paint(row.dot, 0.2, 0.85, 0.3, 1)
            row.dot:Show()
        elseif online == false then
            Paint(row.dot, 0.4, 0.4, 0.42, 1)
            row.dot:Show()
        else
            row.dot:Hide()
        end
        if thread.id == selected then
            Paint(row.bg, C.WASH_R, C.WASH_G, C.WASH_B, C.WASH_A)
            row.accent:Show()
            row.name:SetTextColor(C.GOLD_R, C.GOLD_G, C.GOLD_B)
        else
            Paint(row.bg, 0.06, 0.06, 0.08, 0.20)
            row.accent:Hide()
            row.name:SetTextColor(0.82, 0.82, 0.85)
        end
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                ShowMenu(self, {
                    { text = History.IsPinned(thread.id) and "Unpin" or "Pin", click = function()
                        History.TogglePin(thread.id)
                        UI.Refresh()
                    end },
                    { text = History.IsMuted(thread.id) and "Unmute" or "Mute", click = function()
                        History.ToggleMute(thread.id)
                        UI.Refresh()
                    end },
                    { text = "Mark read", click = function()
                        History.ClearUnread(thread.id)
                        UI.Refresh()
                    end },
                })
            else
                SelectThread(thread.id)
            end
        end)
        row:Show()
        y = y + C.ROW_H + 1
    end
    for i = #list + 1, #refs.rows do
        refs.rows[i]:Hide()
    end
    refs.sideChild:SetHeight(max(y, 1))
    if refs.sideEmpty then
        refs.sideEmpty:SetShown(#list == 0)
    end
    if refs.channelHead then
        refs.channelHead:SetShown(tab == "channels")
    end
    if refs.sideScroll then
        if tab == "channels" then
            refs.sideScroll:SetPoint("TOPLEFT", 4, -C.SIDE_LIST_TOP)
        else
            refs.sideScroll:SetPoint("TOPLEFT", 4, -34)
        end
    end
end

local function RefreshLog()
    local id = State.selected or CharDB().selected
    local thread = id and History.GetThread(id)
    if refs.convo then
        refs.convo:SetText(thread and (thread.name or id) or "")
    end
    if refs.convoType then
        local kind = ""
        if thread then
            if thread.kind == "bn" then
                kind = "[Battle.net]"
            elseif thread.kind == "whisper" then
                kind = "[Whisper]"
            elseif thread.channelKey == "GUILD" or thread.chatType == "GUILD" then
                kind = "[Guild]"
            elseif thread.tab == "groups" then
                kind = "[Group]"
            else
                kind = "[Channel]"
            end
        end
        refs.convoType:SetText(kind)
    end
    if refs.headerBar then
        refs.headerBar:SetShown(thread and true or false)
    end
    if refs.headerLine then
        refs.headerLine:SetShown(thread and true or false)
    end
    if refs.muteBtn and thread then
        refs.muteBtn:SetText(History.IsMuted(thread.id) and "Unmute" or "Mute")
    end
    local lines = thread and History.BuildLines(thread) or {}
    if refs.logEmpty then
        refs.logEmpty:SetShown(not thread or #lines == 0)
        if thread and #lines == 0 then
            refs.logEmpty:SetText("No messages in this conversation yet")
        else
            refs.logEmpty:SetText("Select a conversation to view messages")
        end
    end
    local fontSize = Settings().fontSize or 13
    local y = 0
    for i = 1, #lines do
        local info = lines[i]
        local line = AcquireLine(i)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", refs.logChild, "TOPLEFT", 0, -y)
        line:SetPoint("TOPRIGHT", refs.logChild, "TOPRIGHT", 0, -y)
        line.info = info
        line.text:SetFont((line.text:GetFont()), fontSize, "")
        if info.kind == "date" then
            line.card:Hide()
            line.edgeT:Hide()
            line.edgeB:Hide()
            line.edgeL:Hide()
            line.edgeR:Hide()
            line.name:Hide()
            line.stamp:Hide()
            line.text:ClearAllPoints()
            line.text:SetPoint("LEFT", 4, 0)
            line.text:SetPoint("RIGHT", -4, 0)
            line.text:SetJustifyH("CENTER")
            line.text:SetText("|cffFFD100" .. info.text .. "|r")
            line:SetHeight(C.LINE_H + 6)
            y = y + C.LINE_H + 10
        else
            line.card:Show()
            line.edgeT:Show()
            line.edgeB:Show()
            line.edgeL:Show()
            line.edgeR:Show()
            line.name:Show()
            line.stamp:Show()
            local r, g, b = Fn.ClassColor(info.class)
            line.name:SetTextColor(r, g, b)
            line.name:SetText(info.from or "Unknown")
            line.stamp:SetText(info.stampText or "")
            line.text:ClearAllPoints()
            line.text:SetPoint("TOPLEFT", 12, -20)
            line.text:SetPoint("RIGHT", -12, 0)
            line.text:SetJustifyH("LEFT")
            line.text:SetText(info.body or info.raw or "")
            local textH = C.LINE_H
            if line.text.GetStringHeight then
                local h = line.text:GetStringHeight()
                if h and h > textH then
                    textH = h
                end
            end
            local height = 8 + 14 + textH + 8
            line:SetHeight(height)
            y = y + height + 4
        end
        line:SetScript("OnClick", function(self, button)
            if button ~= "RightButton" or not self.info or self.info.kind ~= "msg" then
                return
            end
            local msg = self.info
            ShowMenu(self, {
                { text = "Reply", click = function()
                    if refs.input then
                        refs.input:SetText("\"" .. (msg.raw or "") .. "\" ")
                        refs.input:SetFocus()
                    end
                end },
                { text = "Copy", click = function()
                    Fn.CopyText(msg.raw)
                end },
                { text = "Ignore / Block", click = function()
                    Fn.IgnoreSender(thread, msg.from)
                end },
            })
        end)
        line:Show()
    end
    for i = #lines + 1, #refs.lines do
        refs.lines[i]:Hide()
    end
    refs.logChild:SetHeight(max(y, 1))
    if refs.logScroll and refs.logScroll.SetVerticalScroll then
        local range = refs.logScroll:GetVerticalScrollRange() or 0
        refs.logScroll:SetVerticalScroll(range)
    end
end

local function RefreshPicker()
    if not refs.picker then
        return
    end
    local groups = Channels.Checklist()
    local y = -6
    local used = 0
    for g = 1, #groups do
        used = used + 1
        local head = refs.checks[used]
        if not head then
            head = CreateFrame("Frame", nil, refs.picker)
            head:SetHeight(18)
            head.label = Label(head, "GameFontNormal", 1, 0.82, 0)
            head.label:SetPoint("LEFT", 8, 0)
            refs.checks[used] = head
        end
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", 0, y)
        head:SetPoint("TOPRIGHT", 0, y)
        head.label:SetText(groups[g].title)
        if head.check then
            head.check:Hide()
        end
        head:Show()
        y = y - 20
        for i = 1, #groups[g].items do
            local item = groups[g].items[i]
            used = used + 1
            local row = refs.checks[used]
            if not row then
                row = CreateFrame("Button", nil, refs.picker)
                row:SetHeight(22)
                local okCheck, check = pcall(CreateFrame, "CheckButton", nil, row, "UICheckButtonTemplate")
                row.check = (okCheck and check) or CreateFrame("CheckButton", nil, row)
                row.check:SetSize(22, 22)
                row.check:SetPoint("LEFT", 8, 0)
                row.label = Label(row, "GameFontHighlight", 1, 1, 1)
                row.label:SetPoint("LEFT", 32, 0)
                refs.checks[used] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, y)
            row:SetPoint("TOPRIGHT", 0, y)
            row.label:SetText(item.name)
            row.check:SetChecked(item.watched)
            row.check:SetScript("OnClick", function(self)
                Channels.SetWatched(item.key, self:GetChecked() and true or false)
            end)
            row:SetScript("OnClick", function()
                local nextVal = not Channels.IsWatched(item.key)
                row.check:SetChecked(nextVal)
                Channels.SetWatched(item.key, nextVal)
            end)
            row:Show()
            y = y - 24
        end
    end
    for i = used + 1, #refs.checks do
        refs.checks[i]:Hide()
    end
    refs.picker:SetHeight(max(40, -y + 8))
end

function UI.Refresh()
    UI.UpdateLauncher()
    if not frame or not frame:IsShown() then
        return
    end
    RefreshTabs()
    RefreshSidebar()
    RefreshLog()
    if refs.picker and refs.picker:IsShown() then
        RefreshPicker()
    end
    if refs.quick then
        refs.quick:SetShown(Settings().quickReply ~= false)
    end
end

local function SendCurrent()
    if not refs.input then
        return
    end
    local text = refs.input:GetText()
    local id = State.selected
    local thread = id and History.GetThread(id)
    if not thread then
        Fn.Print("Select a conversation first.")
        return
    end
    if Fn.Send(thread, text) then
        refs.input:SetText("")
        History.SetDraft(id, nil)
        if refs.inputHint then
            refs.inputHint:Show()
        end
    end
end

local function CreatePicker()
    local picker = CreateFrame("Frame", nil, frame)
    picker:SetPoint("TOPLEFT", refs.sidebar, "TOPLEFT", 0, -C.SIDE_LIST_TOP)
    picker:SetPoint("TOPRIGHT", refs.sidebar, "TOPRIGHT", 0, -C.SIDE_LIST_TOP)
    picker:SetFrameLevel(frame:GetFrameLevel() + 8)
    PaintPanel(picker, "inset", C.SIDE_R, C.SIDE_G, C.SIDE_B, C.SIDE_A)
    picker:Hide()
    refs.picker = picker
end

local function HideExtraCloses(host, keep)
    if not host then
        return
    end
    local extras = {
        host.CloseButton,
        host.closeBtn,
        host.Close,
        host.CloseButtonNineSlice and host.CloseButtonNineSlice.Button,
        host.TitleContainer and host.TitleContainer.CloseButton,
    }
    for i = 1, #extras do
        local extra = extras[i]
        if extra and extra ~= keep then
            extra:Hide()
            if extra.EnableMouse then
                extra:EnableMouse(false)
            end
        end
    end
end

local function MakeCloseButton(parent)
    local host = frame or parent
    local btn = ResolveCloseButton(host)
    if not btn then
        local ok = pcall(function()
            btn = CreateFrame("Button", nil, host, "UIPanelCloseButton")
        end)
        if not ok or not btn then
            btn = CreateFrame("Button", nil, host)
            btn:SetSize(24, 24)
            btn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -4, -4)
            local normal = btn:CreateTexture(nil, "ARTWORK")
            normal:SetAllPoints()
            normal:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
            btn:SetNormalTexture(normal)
            local pushed = btn:CreateTexture(nil, "ARTWORK")
            pushed:SetAllPoints()
            pushed:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
            btn:SetPushedTexture(pushed)
            local highlight = btn:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
            highlight:SetBlendMode("ADD")
            btn:SetHighlightTexture(highlight)
        end
    end
    if not btn or not host then
        return nil
    end
    btn:ClearAllPoints()
    btn:SetPoint("RIGHT", parent, "RIGHT", -4, 0)
    btn:Show()
    if btn.SetAlpha then
        btn:SetAlpha(1)
    end
    if btn.EnableMouse then
        btn:EnableMouse(true)
    end
    if btn.Enable then
        btn:Enable()
    end
    btn:SetFrameLevel((parent:GetFrameLevel() or 1) + 10)
    refs.close = btn
    HideExtraCloses(host, btn)
    btn:SetScript("OnClick", function()
        UI.Hide()
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Close", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return btn
end

local function MakeGearButton(parent, close)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(20, 20)
    btn:ClearAllPoints()
    if close then
        btn:SetPoint("RIGHT", close, "LEFT", -4, 0)
    else
        btn:SetPoint("RIGHT", parent, "RIGHT", -28, 0)
    end
    btn:SetFrameLevel((parent:GetFrameLevel() or 1) + 10)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    icon:SetVertexColor(0.62, 0.52, 0.32, 0.95)
    btn.icon = icon
    btn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    btn:SetScript("OnClick", function()
        if ns.Options.Open then
            ns.Options.Open()
        end
    end)
    btn:SetScript("OnEnter", function(self)
        if self.icon then
            self.icon:SetVertexColor(1, 0.85, 0.45, 1)
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Settings", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function(self)
        if self.icon then
            self.icon:SetVertexColor(0.62, 0.52, 0.32, 0.95)
        end
        GameTooltip:Hide()
    end)
    refs.gear = btn
    return btn
end

H.Paint = Paint
H.MakeTex = MakeTex
H.Label = Label
H.TryFrame = TryFrame
H.PaintPanel = PaintPanel
H.Hairline = Hairline
H.FormatWhen = FormatWhen
H.ThreadIcon = ThreadIcon
H.HideNativeFill = HideNativeFill
H.HideNativeCloses = HideNativeCloses
H.ResolveCloseButton = ResolveCloseButton
H.StripSearchChrome = StripSearchChrome
H.CompactButton = CompactButton
H.PanelButton = PanelButton
H.MakeBadge = MakeBadge
H.MakeCloseButton = MakeCloseButton
H.MakeGearButton = MakeGearButton
H.CreatePicker = CreatePicker
H.SavePos = SavePos
H.RestorePos = RestorePos
H.SaveSize = SaveSize
H.QueueReflow = QueueReflow
H.ClampSize = ClampSize
H.Settings = Settings
H.SendCurrent = SendCurrent
H.SetTab = SetTab
H.RefreshPicker = RefreshPicker

local function BuildTitleBar(parent)
    if not parent then
        return
    end
    if parent.TitleText then
        parent.TitleText:Hide()
    end
    if parent.TitleContainer and parent.TitleContainer.TitleText then
        parent.TitleContainer.TitleText:Hide()
    end
    if parent.portrait then
        parent.portrait:Hide()
    end
    if parent.PortraitContainer then
        parent.PortraitContainer:Hide()
    end
    HideNativeCloses(parent)
    local titleTop = parent._xiusNativeChrome and C.TITLE_TOP or C.INSET
    local titleInset = parent._xiusNativeChrome and 4 or C.INSET
    local titleBar = CreateFrame("Frame", nil, parent)
    titleBar:SetPoint("TOPLEFT", parent, "TOPLEFT", titleInset, -titleTop)
    titleBar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -titleInset, -titleTop)
    titleBar:SetHeight(C.HEADER_H)
    titleBar:SetFrameLevel((parent:GetFrameLevel() or 1) + 6)
    local titleBg = H.MakeTex(titleBar, "BACKGROUND", C.HEADER_R, C.HEADER_G, C.HEADER_B, C.HEADER_A)
    titleBg:SetAllPoints(titleBar)
    titleBar.bg = titleBg
    refs.titleBar = titleBar
    refs.title = H.Label(titleBar, "GameFontNormal", C.GOLD_R, C.GOLD_G, C.GOLD_B)
    refs.title:ClearAllPoints()
    refs.title:SetPoint("CENTER", titleBar, "CENTER", 0, 0)
    refs.title:SetJustifyH("CENTER")
    refs.title:SetText("Xius Chat")
    refs.title:SetDrawLayer("OVERLAY")
    local close = H.MakeCloseButton(titleBar)
    H.MakeGearButton(titleBar, close)
end

local function BuildSidebar(parent)
    local titleTop = parent._xiusNativeChrome and C.TITLE_TOP or C.INSET
    refs.sidebar = CreateFrame("Frame", nil, parent)
    refs.sidebar:SetPoint("TOPLEFT", C.INSET, -(titleTop + C.HEADER_H + 4))
    refs.sidebar:SetPoint("BOTTOMLEFT", C.INSET, C.INSET + C.FOOTER_H + 1)
    refs.sidebar:SetWidth(C.SIDE_W)
    H.PaintPanel(refs.sidebar, "inset", C.SIDE_R, C.SIDE_G, C.SIDE_B, C.SIDE_A)

    refs.sideEmpty = H.Label(refs.sidebar, "GameFontDisable", C.HINT_R, C.HINT_G, C.HINT_B)
    refs.sideEmpty:SetPoint("CENTER", 0, -8)
    refs.sideEmpty:SetJustifyH("CENTER")
    refs.sideEmpty:SetText("No conversations yet")
    refs.sideEmpty:Hide()

    refs.searchBox = CreateFrame("Frame", nil, refs.sidebar, "BackdropTemplate")
    refs.searchBox:SetPoint("TOPLEFT", 8, -8)
    refs.searchBox:SetPoint("TOPRIGHT", -8, -8)
    refs.searchBox:SetHeight(22)
    if refs.searchBox.SetBackdrop then
        refs.searchBox:SetBackdrop({
            bgFile = C.WHITE,
            edgeFile = C.WHITE,
            tile = false,
            edgeSize = 1,
            insets = { left = 0, right = 0, top = 0, bottom = 0 },
        })
        refs.searchBox:SetBackdropColor(C.INSET_R, C.INSET_G, C.INSET_B, C.INSET_A)
        refs.searchBox:SetBackdropBorderColor(C.BORDER_R, C.BORDER_G, C.BORDER_B, C.BORDER_A)
    end
    refs.search = H.TryFrame("EditBox", "XiusChatSearchBox", refs.searchBox, { "SearchBoxTemplate", "InputBoxTemplate" })
    refs.search:SetPoint("TOPLEFT", 4, -1)
    refs.search:SetPoint("BOTTOMRIGHT", -4, 1)
    refs.search:SetAutoFocus(false)
    StripSearchChrome(refs.search)
    if refs.search.Instructions then
        refs.search.Instructions:SetText("Search")
        refs.search.Instructions:SetTextColor(C.HINT_R, C.HINT_G, C.HINT_B)
    end
    refs.search:SetScript("OnTextChanged", function(self)
        if _G.SearchBoxTemplate_OnTextChanged then
            pcall(_G.SearchBoxTemplate_OnTextChanged, self)
        end
        StripSearchChrome(self)
        UI.Refresh()
    end)
    refs.search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)

    refs.channelHead = CreateFrame("Frame", nil, refs.sidebar)
    refs.channelHead:SetPoint("TOPLEFT", 8, -34)
    refs.channelHead:SetPoint("TOPRIGHT", -8, -34)
    refs.channelHead:SetHeight(C.CHAN_HEAD_H)
    refs.channelHead.label = H.Label(refs.channelHead, "GameFontNormalSmall", 0.70, 0.64, 0.48)
    refs.channelHead.label:SetPoint("LEFT", 2, 0)
    refs.channelHead.label:SetText("WATCHED CHANNELS")
    refs.channelHead.filter = H.CompactButton(refs.channelHead, "Filter", 52, 18)
    refs.channelHead.filter:SetPoint("RIGHT", 0, 0)
    refs.channelHead.filter:SetScript("OnClick", function()
        refs.pickerWanted = not refs.pickerWanted
        if refs.picker then
            refs.picker:SetShown(refs.pickerWanted)
            if refs.pickerWanted then
                ns.Channels.RefreshJoined()
                H.RefreshPicker()
            end
        end
    end)
    refs.channelHead:Hide()

    refs.sideScroll = CreateFrame("ScrollFrame", nil, refs.sidebar)
    refs.sideScroll:SetPoint("TOPLEFT", 4, -34)
    refs.sideScroll:SetPoint("BOTTOMRIGHT", -4, 4)
    refs.sideChild = CreateFrame("Frame", nil, refs.sideScroll)
    refs.sideChild:SetSize(C.SIDE_W - 12, 1)
    refs.sideScroll:SetScrollChild(refs.sideChild)
    refs.sideScroll:EnableMouseWheel(true)
    refs.sideScroll:SetScript("OnMouseWheel", function(self, delta)
        local nextVal = (self:GetVerticalScroll() or 0) - (delta * C.ROW_H)
        self:SetVerticalScroll(max(0, min(self:GetVerticalScrollRange() or 0, nextVal)))
    end)
end

local function BuildLog(parent)
    refs.log = CreateFrame("Frame", nil, parent)
    refs.log:SetPoint("TOPLEFT", refs.sidebar, "TOPRIGHT", C.SPLIT_GAP + 6, 0)
    refs.log:SetPoint("BOTTOMRIGHT", -C.INSET, C.INSET + C.FOOTER_H + C.INPUT_H + 8)
    H.PaintPanel(refs.log, "inset", C.INNER_R, C.INNER_G, C.INNER_B, C.INNER_A)

    refs.headerBar = CreateFrame("Frame", nil, refs.log)
    refs.headerBar:SetPoint("TOPLEFT", 1, -1)
    refs.headerBar:SetPoint("TOPRIGHT", -1, -1)
    refs.headerBar:SetHeight(C.CONVO_H)
    local headerFill = H.MakeTex(refs.headerBar, "BACKGROUND", C.HEADER_R, C.HEADER_G, C.HEADER_B, C.HEADER_A)
    headerFill:SetAllPoints()
    refs.headerBar.fill = headerFill
    -- Header hairline is drawn on the parent so it meets the sidebar split.

    refs.convo = H.Label(refs.headerBar, "GameFontNormal", 1, 0.82, 0)
    refs.convo:SetPoint("LEFT", 8, 0)
    refs.convoType = H.Label(refs.headerBar, "GameFontDisableSmall", 0.70, 0.64, 0.48)
    refs.convoType:SetPoint("LEFT", refs.convo, "RIGHT", 6, 0)

    refs.copyBtn = H.CompactButton(refs.headerBar, "Copy", 52, 20)
    refs.copyBtn:SetPoint("RIGHT", -6, 0)
    refs.copyBtn:SetScript("OnClick", function()
        local id = ns.State.selected
        local thread = id and ns.History.GetThread(id)
        if thread and thread.preview then
            ns.Fn.CopyText(thread.preview)
        end
    end)
    refs.muteBtn = H.CompactButton(refs.headerBar, "Mute", 56, 20)
    refs.muteBtn:SetPoint("RIGHT", refs.copyBtn, "LEFT", -4, 0)
    refs.muteBtn:SetScript("OnClick", function()
        local id = ns.State.selected
        if id then
            ns.History.ToggleMute(id)
            UI.Refresh()
        end
    end)
    refs.clearBtn = H.CompactButton(refs.headerBar, "Clear", 52, 20)
    refs.clearBtn:SetPoint("RIGHT", refs.muteBtn, "LEFT", -4, 0)
    refs.clearBtn:SetScript("OnClick", function()
        local id = ns.State.selected
        if id then
            ns.History.ClearThread(id)
            UI.Refresh()
        end
    end)
    refs.headerBar:Hide()

    refs.logEmpty = H.Label(refs.log, "GameFontDisable", C.HINT_R, C.HINT_G, C.HINT_B)
    refs.logEmpty:SetPoint("CENTER", 0, 0)
    refs.logEmpty:SetWidth(280)
    refs.logEmpty:SetJustifyH("CENTER")
    refs.logEmpty:SetText("Select a conversation to view messages")

    refs.logScroll = CreateFrame("ScrollFrame", nil, refs.log)
    refs.logScroll:SetPoint("TOPLEFT", 6, -C.CONVO_H - 4)
    refs.logScroll:SetPoint("BOTTOMRIGHT", -6, 6)
    refs.logChild = CreateFrame("Frame", nil, refs.logScroll)
    refs.logChild:SetSize(500, 1)
    refs.logScroll:SetScrollChild(refs.logChild)
    refs.logScroll:EnableMouseWheel(true)
    refs.logScroll:SetScript("OnMouseWheel", function(self, delta)
        local nextVal = (self:GetVerticalScroll() or 0) - (delta * 24)
        self:SetVerticalScroll(max(0, min(self:GetVerticalScrollRange() or 0, nextVal)))
    end)
    refs.logScroll:SetScript("OnSizeChanged", function(self)
        local width = self:GetWidth()
        if type(width) == "number" and width > 0 then
            refs.logChild:SetWidth(width)
        end
        QueueReflow()
    end)
end

local function BuildInput(parent)
    refs.inputBox = CreateFrame("Frame", nil, parent)
    refs.inputBox:SetPoint("BOTTOMLEFT", refs.log, "BOTTOMLEFT", 0, -C.INPUT_H - 6)
    refs.inputBox:SetPoint("BOTTOMRIGHT", refs.log, "BOTTOMRIGHT", -148, -C.INPUT_H - 6)
    refs.inputBox:SetHeight(C.INPUT_H)
    H.PaintPanel(refs.inputBox, "inset", C.INSET_R, C.INSET_G, C.INSET_B, C.INSET_A)

    refs.input = CreateFrame("EditBox", nil, refs.inputBox)
    refs.input:SetPoint("TOPLEFT", 4, -2)
    refs.input:SetPoint("BOTTOMRIGHT", -4, 2)
    refs.input:SetAutoFocus(false)
    refs.input:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlight)
    refs.input:SetTextInsets(6, 6, 0, 0)
    refs.inputHint = H.Label(refs.inputBox, "GameFontDisable", C.HINT_R, C.HINT_G, C.HINT_B)
    refs.inputHint:SetPoint("LEFT", 10, 0)
    refs.inputHint:SetText("Enter to send")
    refs.input:SetScript("OnEnterPressed", function()
        H.SendCurrent()
    end)
    refs.input:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    refs.input:SetScript("OnTextChanged", function(self)
        if refs.inputHint then
            refs.inputHint:SetShown((self:GetText() or "") == "")
        end
    end)
    refs.input:SetScript("OnEditFocusLost", function()
        UI.SaveDraft()
    end)
    if refs.input.SetHyperlinksEnabled then
        refs.input:SetHyperlinksEnabled(true)
    end

    local send = H.PanelButton(parent, "Send", 68, C.INPUT_H)
    send:SetPoint("LEFT", refs.inputBox, "RIGHT", 6, 0)
    send:SetScript("OnClick", H.SendCurrent)

    refs.quick = H.PanelButton(parent, "Reply", 68, C.INPUT_H)
    refs.quick:SetPoint("LEFT", send, "RIGHT", 4, 0)
    refs.quick:SetScript("OnClick", function()
        local id = ns.State.selected
        local thread = id and ns.History.GetThread(id)
        if thread and thread.preview then
            refs.input:SetText("\"" .. thread.preview .. "\" ")
            refs.input:SetFocus()
        end
    end)
    refs.quick:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Quick reply")
        GameTooltip:Show()
    end)
    refs.quick:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function BuildTabs(parent)
    local footer = CreateFrame("Frame", nil, parent)
    footer:SetPoint("BOTTOMLEFT", C.INSET, C.INSET)
    footer:SetPoint("BOTTOMRIGHT", -C.INSET, C.INSET)
    footer:SetHeight(C.FOOTER_H)
    refs.footer = footer
    local footerFill = H.MakeTex(footer, "BACKGROUND", C.FOOTER_R, C.FOOTER_G, C.FOOTER_B, C.FOOTER_A)
    footerFill:SetAllPoints()

    local tabs = { "whispers", "groups", "channels" }
    local labels = { whispers = "Whispers", groups = "Groups", channels = "Channels" }
    local widths = { 78, 72, 88 }
    local x = 4
    for i = 1, #tabs do
        local id = tabs[i]
        local tabW = widths[i]
        local tab = CreateFrame("Button", nil, footer)
        tab:SetSize(tabW, C.TAB_H)
        tab:SetPoint("LEFT", footer, "LEFT", x, 0)
        x = x + tabW + 6
        tab.bg = H.MakeTex(tab, "BACKGROUND", 0.06, 0.06, 0.08, 0.40)
        tab.bg:SetAllPoints()
        tab.label = H.Label(tab, "GameFontNormal", 0.82, 0.82, 0.85)
        tab.label:SetPoint("CENTER", -6, 1)
        tab.label:SetJustifyH("CENTER")
        tab.label:SetText(labels[id])
        tab.badge = H.MakeBadge(tab, 14)
        tab.badge:SetPoint("LEFT", tab.label, "RIGHT", 2, 6)
        tab.underline = H.MakeTex(tab, "ARTWORK", C.GOLD_R, C.GOLD_G, C.GOLD_B, 0.95)
        tab.underline:SetHeight(2)
        tab.underline:SetPoint("BOTTOMLEFT", 8, 2)
        tab.underline:SetPoint("BOTTOMRIGHT", -8, 2)
        tab.underline:Hide()
        tab:SetScript("OnClick", function()
            H.SetTab(id)
        end)
        refs.tabs[id] = tab
    end

    refs.markAll = CreateFrame("Button", nil, footer)
    refs.markAll:SetSize(110, C.TAB_H)
    refs.markAll:SetPoint("RIGHT", footer, "RIGHT", -4, 0)
    refs.markAll.label = H.Label(refs.markAll, "GameFontNormalSmall", 0.85, 0.72, 0.42)
    refs.markAll.label:SetPoint("RIGHT", 0, 0)
    refs.markAll.label:SetJustifyH("RIGHT")
    refs.markAll.label:SetText("Mark All Read")
    refs.markAll:SetScript("OnClick", function()
        ns.History.MarkAllRead()
        UI.Refresh()
    end)
    refs.markAll:SetScript("OnEnter", function(self)
        self.label:SetTextColor(1, 0.82, 0)
    end)
    refs.markAll:SetScript("OnLeave", function(self)
        self.label:SetTextColor(0.85, 0.72, 0.42)
    end)

    local grip = CreateFrame("Button", nil, parent)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -C.INSET, C.INSET)
    grip:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    if grip.GetNormalTexture and grip:GetNormalTexture() then
        grip:GetNormalTexture():SetVertexColor(0.62, 0.52, 0.32, 0.90)
    end
    if grip.GetPushedTexture and grip:GetPushedTexture() then
        grip:GetPushedTexture():SetVertexColor(0.72, 0.60, 0.36, 1)
    end
    grip:SetScript("OnMouseDown", function()
        parent:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        parent:StopMovingOrSizing()
        H.SavePos()
        ReflowLayout()
    end)
    refs.grip = grip
end

local function BuildDividers(parent)
    local inset = C.INSET
    local titleTop = parent._xiusNativeChrome and C.TITLE_TOP or inset
    local titleInset = parent._xiusNativeChrome and 4 or inset
    local titleY = -(titleTop + C.HEADER_H)
    local footerY = inset + C.FOOTER_H
    local splitX = inset + C.SIDE_W + C.SPLIT_GAP

    refs.titleLine = Hairline(parent, false)
    refs.titleLine:SetPoint("TOPLEFT", parent, "TOPLEFT", titleInset, titleY)
    refs.titleLine:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -titleInset, titleY)

    refs.footerLine = Hairline(parent, false)
    refs.footerLine:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", inset, footerY)
    refs.footerLine:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, footerY)

    refs.sideSplit = Hairline(parent, true)
    refs.sideSplit:SetPoint("TOPLEFT", parent, "TOPLEFT", splitX, titleY)
    refs.sideSplit:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", splitX, footerY)

    refs.headerLine = Hairline(parent, false)
    refs.headerLine:SetPoint("LEFT", refs.sideSplit, "RIGHT", 0, 0)
    refs.headerLine:SetPoint("RIGHT", parent, "RIGHT", -inset, 0)
    refs.headerLine:SetPoint("TOP", refs.headerBar, "BOTTOM", 0, 0)
    refs.headerLine:Hide()

    refs.inputLine = Hairline(parent, false)
    refs.inputLine:SetPoint("LEFT", refs.sideSplit, "RIGHT", 0, 0)
    refs.inputLine:SetPoint("RIGHT", parent, "RIGHT", -inset, 0)
    refs.inputLine:SetPoint("BOTTOM", refs.inputBox, "TOP", 0, 1)
end

local function CreateMain()
    if frame then
        return frame
    end
    local native = false
    local okNative = pcall(function()
        frame = CreateFrame("Frame", "XiusChatFrame", UIParent, "SettingsFrameTemplate")
    end)
    if okNative and frame then
        native = true
        frame._xiusNativeChrome = true
    else
        frame = CreateFrame("Frame", "XiusChatFrame", UIParent, "BackdropTemplate")
    end
    frame:SetSize(C.WIN_W, C.WIN_H)
    HideNativeFill(frame)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(80)
    if frame.SetToplevel then
        frame:SetToplevel(true)
    end
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(C.MIN_W, C.MIN_H, C.MAX_W, C.MAX_H)
    else
        if frame.SetMinResize then
            frame:SetMinResize(C.MIN_W, C.MIN_H)
        end
        if frame.SetMaxResize then
            frame:SetMaxResize(C.MAX_W, C.MAX_H)
        end
    end
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        H.SavePos()
    end)
    frame:SetScript("OnShow", function(self)
        self:SetFrameStrata("DIALOG")
        self:Raise()
        HideNativeCloses(self)
        if self.TitleText then
            self.TitleText:Hide()
        end
        if refs.close then
            if refs.titleBar then
                refs.close:ClearAllPoints()
                refs.close:SetPoint("RIGHT", refs.titleBar, "RIGHT", -4, 0)
            end
            refs.close:Show()
            refs.close:SetAlpha(1)
            refs.close:EnableMouse(true)
        end
        QueueReflow()
    end)
    frame:SetScript("OnSizeChanged", function()
        QueueReflow()
    end)
    frame:Hide()
    H.PaintPanel(frame, native and "panel" or "dialog", C.OUTER_R, C.OUTER_G, C.OUTER_B, C.OUTER_A)
    local outerFill = H.MakeTex(frame, "BACKGROUND", C.OUTER_R, C.OUTER_G, C.OUTER_B, C.OUTER_A)
    outerFill:SetPoint("TOPLEFT", 4, -4)
    outerFill:SetPoint("BOTTOMRIGHT", -4, 4)
    if outerFill.SetGradient and _G.CreateColor then
        pcall(outerFill.SetGradient, outerFill, "VERTICAL", _G.CreateColor(0.05, 0.04, 0.04, 0.94), _G.CreateColor(0.09, 0.08, 0.07, 0.90))
    end

    BuildTitleBar(frame)
    BuildSidebar(frame)
    BuildLog(frame)
    BuildInput(frame)
    BuildTabs(frame)
    BuildDividers(frame)

    H.CreatePicker()
    H.RestorePos()
    frame:SetScale(H.Settings().scale or 1)

    if _G.UISpecialFrames then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "XiusChatFrame"
    end
    return frame
end

function H.CreateLauncher()
    -- The dock can fade or hide independently of the chat frame.
    launcher = CreateFrame("Button", "XiusChatLauncher", UIParent)
    launcher:Hide()
    launcher:SetSize(C.LAUNCHER_SIZE, C.LAUNCHER_SIZE)
    launcher:SetAlpha(1)
    launcher:SetClampedToScreen(true)
    launcher:EnableMouse(true)
    launcher:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")

    local icon = launcher:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(launcher)
    if icon:SetTexture(C.LAUNCHER_TEX) == false then
        icon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
    end
    icon:SetTexCoord(0, 1, 0, 1)
    icon:SetVertexColor(1, 1, 1, 1)
    if icon.SetSnapToPixelGrid then
        icon:SetSnapToPixelGrid(false)
    end
    if icon.SetTexelSnappingBias then
        icon:SetTexelSnappingBias(0)
    end
    launcher.icon = icon

    local badge = MakeBadge(launcher, 16)
    badge:SetPoint("TOPRIGHT", launcher, "TOPRIGHT", 3, 3)
    launcher.badge = badge
    launcher.badgeText = badge.text

    launcher:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if ns.Options.Open then
                ns.Options.Open()
            end
            return
        end
        if button == "MiddleButton" then
            if rootNS.Rides and rootNS.Rides.ToggleStandalone then
                rootNS.Rides.ToggleStandalone()
            end
            return
        end
        if _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
            History.MarkAllRead()
            UI.Refresh()
            return
        end
        UI.Toggle()
    end)
    launcher:SetScript("OnEnter", function(self)
        if self.icon then
            self.icon:SetVertexColor(1, 0.95, 0.85)
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Xius Chat", 1, 0.82, 0)
        GameTooltip:AddLine("Left-Click: Open/Close Xius Chat", 1, 1, 1)
        GameTooltip:AddLine("Middle-Click: Open Rides", 1, 1, 1)
        GameTooltip:AddLine("Right-Click: Options", 1, 1, 1)
        GameTooltip:AddLine("Shift+Left-Click: Mark All Read", 1, 1, 1)
        GameTooltip:Show()
    end)
    launcher:SetScript("OnLeave", function(self)
        if self.icon then
            self.icon:SetVertexColor(1, 1, 1, 1)
        end
        GameTooltip:Hide()
    end)

    if hooksecurefunc then
        if type(_G.FCFDock_SelectWindow) == "function" then
            hooksecurefunc("FCFDock_SelectWindow", UI.UpdateLauncher)
        end
        if type(_G.FCF_SelectDockFrame) == "function" then
            hooksecurefunc("FCF_SelectDockFrame", UI.UpdateLauncher)
        end
        if type(_G.FCF_Tab_OnClick) == "function" then
            hooksecurefunc("FCF_Tab_OnClick", UI.UpdateLauncher)
        end
    end
end

function UI.ApplySettings()
    if frame then
        frame:SetScale(Settings().scale or 1)
        PaintPanel(frame, frame._xiusNativeChrome and "panel" or "dialog", C.OUTER_R, C.OUTER_G, C.OUTER_B, C.OUTER_A)
        if refs.sidebar then
            PaintPanel(refs.sidebar, "inset", C.SIDE_R, C.SIDE_G, C.SIDE_B, C.SIDE_A)
        end
        if refs.log then
            PaintPanel(refs.log, "inset", C.INNER_R, C.INNER_G, C.INNER_B, C.INNER_A)
        end
        if refs.inputBox then
            PaintPanel(refs.inputBox, "inset", C.INSET_R, C.INSET_G, C.INSET_B, C.INSET_A)
        end
        if refs.titleBar and refs.titleBar.bg then
            Paint(refs.titleBar.bg, C.HEADER_R, C.HEADER_G, C.HEADER_B, C.HEADER_A)
        end
        if refs.headerBar and refs.headerBar.fill then
            Paint(refs.headerBar.fill, C.HEADER_R, C.HEADER_G, C.HEADER_B, C.HEADER_A)
        end
        UI.Refresh()
    else
        UI.UpdateLauncher()
    end
end

function UI.Show(autoOpen)
    if not Fn.IsEnabled() then
        Fn.Print("Xius Chat is disabled. Use /xchat options to enable it.")
        return
    end
    -- Automatic pop-ups must never steal focus during combat.
    if autoOpen and Fn.InCombatLocked() then
        return
    end
    CreateMain()
    if frame:IsShown() then
        UI.Refresh()
        return
    end
    State.tab = CurrentTab()
    State.selected = CharDB().selected
    frame:Show()
    if State.selected then
        History.ClearUnread(State.selected)
        refs.input:SetText(History.GetDraft(State.selected) or "")
        if refs.inputHint then
            refs.inputHint:SetShown((refs.input:GetText() or "") == "")
        end
    end
    UI.Refresh()
    UI.UpdateLauncher()
end

function UI.Toggle()
    if not Fn.IsEnabled() then
        Fn.Print("Xius Chat is disabled. Use /xchat options to enable it.")
        return
    end
    CreateMain()
    if frame:IsShown() then
        UI.SaveDraft()
        frame:Hide()
        UI.UpdateLauncher()
        return
    end
    UI.Show()
end

function UI.OpenWhisper(target)
    if not Fn.IsEnabled() then
        return false
    end
    local clean = Fn.NormalizeName and Fn.NormalizeName(target) or Fn.Text(target)
    if not clean or clean == "" then
        return false
    end
    local id = "whisper:" .. string.lower(clean)
    if History and History.EnsureThread then
        History.EnsureThread(id, {
            tab = "whispers",
            kind = "whisper",
            chatType = "WHISPER",
            target = clean,
            name = clean,
        })
    end
    local cdb = CharDB()
    cdb.tab = "whispers"
    cdb.selected = id
    State.tab = "whispers"
    State.selected = id
    UI.Show(false)
    if History and History.ClearUnread then
        History.ClearUnread(id)
    end
    if refs and refs.input and not Fn.InCombatLocked() then
        refs.input:SetText((History and History.GetDraft and History.GetDraft(id)) or "")
        if refs.inputHint then
            refs.inputHint:SetShown((refs.input:GetText() or "") == "")
        end
        pcall(refs.input.SetFocus, refs.input)
    end
    UI.Refresh()
    UI.UpdateLauncher()
    return true
end
