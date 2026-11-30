local addonName = "FellowshipOfForever"
local root = "releases\\0.1.0\\" .. addonName .. "\\"
local files = {
    "Locales.lua",
    "Core\\Database.lua",
    "UI\\MainFrame.lua",
    "Core\\Init.lua",
}

local function noOp() end

local function boot(locale, savedData)
    local frames, messages = {}, {}
    local ns = {}
    local function newWidget()
        return {
            shown = true,
            SetSize = noOp, SetPoint = noOp, SetFrameStrata = noOp, SetBackdrop = noOp,
            SetBackdropColor = noOp, EnableMouse = noOp, SetWidth = noOp, SetJustifyH = noOp,
            SetText = function(self, text) self.text = text end,
            IsShown = function(self) return self.shown end,
            Hide = function(self) self.shown = false end,
            Show = function(self) self.shown = true end,
            SetScript = function(self, name, handler) self[name] = handler end,
            RegisterEvent = function(self, name) self.event = name end,
            UnregisterEvent = function(self) self.event = nil end,
        }
    end
    local env = setmetatable({
        GetLocale = function() return locale end,
        SlashCmdList = {},
        FellowshipOfForeverDB = savedData,
        print = function(message) messages[#messages + 1] = message end,
        CreateFrame = function()
            local frame = newWidget()
            frame.CreateFontString = function(self)
                self.lastFontString = newWidget()
                return self.lastFontString
            end
            frames[#frames + 1] = frame
            return frame
        end,
    }, { __index = _G })

    for _, file in ipairs(files) do
        local chunk = assert(loadfile(root .. file))
        setfenv(chunk, env)(addonName, ns)
    end
    local eventFrame = frames[1]
    eventFrame:OnEvent("ADDON_LOADED", "UnrelatedAddon")
    assert(not env.SlashCmdList.FELLOWSHIPOFFOREVER and env.FellowshipOfForeverDB == savedData)
    eventFrame:OnEvent("ADDON_LOADED", addonName)
    assert(env.SLASH_FELLOWSHIPOFFOREVER1 == "/fof")
    local slash = assert(env.SlashCmdList.FELLOWSHIPOFFOREVER)
    slash(" HELP ")
    assert(messages[#messages]:find("/fof", 1, true))
    slash("")
    return env.FellowshipOfForeverDB, frames[2], slash, messages
end

local saved, overview, slash = boot("deDE")
assert(overview.lastFontString.text == "Spieler: 0\nDungeon-Runs: 0\nGruppensitzungen: 0")
slash("")
assert(not overview:IsShown())
slash("")
assert(overview:IsShown())

saved.global.players["Player-Test"] = { name = "Test" }
saved.global.runs[17] = {}
saved.global.groupSessions[3] = {}
local reloaded, english = boot("frFR", saved)
assert(reloaded == saved and english.lastFontString.text == "Players: 1\nDungeon runs: 1\nGroup sessions: 1")

local unsupported = { global = { schemaVersion = 2 } }
local unchanged, unavailable, _, messages = boot("enUS", unsupported)
assert(unchanged == unsupported and unchanged.global.schemaVersion == 2)
assert(unavailable.lastFontString.text:find("unavailable", 1, true))
assert(messages[1]:find("cannot open", 1, true))
print("V0 smoke test passed")
