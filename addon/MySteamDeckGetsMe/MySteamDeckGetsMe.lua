-- WowVoice: the in-game side of the wowvoice dictation tool (~/my-steam-deck-gets-me/service/wowvoice.py).
--
-- Who does what:
--   the TOOL reads R4 and the right stick from the controller, transcribes, and presses keys:
--     signals (keys that type nothing) and the dictated text itself.
--   this ADDON decides what the ring contains (channels, names, commands: only WoW knows them), draws it,
--     and owns the DICTATION BOX: the text goes into our own edit box and we send it with SendChatMessage
--     inside the tool's key press (a hardware event, which WoW requires for /say and channels).
--   WoW's own chat box is never touched: opening it from addon code made WoW block an action
--   (native gamepad UI), and pressing Enter blind could get out of step with it.
--   If another text field has focus (bag / auction house / recipe search), WoW gives the keys to that field:
--   the box doesn't open and the dictated text simply lands in that field.
--
-- Signals:  Shift+F1..F8   highlight ring slot 1..8 (NW = 8 = Options at the top, Back in sub-rings)
--           Ctrl+Shift+F8  correction: select the chosen word (the tool then types its replacement)
--           Ctrl+Shift+F9  correction: replacement typed     F10 listening   F11 transcribing   F12 idle
--           Ctrl+Shift+F1  ring open     F2 ring close   F3 pick the highlighted slot
--           Ctrl+Shift+F4  open the box (already open: the tool adds to its text)  F5 start the countdown
--           Ctrl+Shift+F6  send the box (no-op if it's closed)   F7 correction (stop the countdown)
-- The ring's top slots must match service/ring.py (TOP).

local VERSION = "0.6.6"
local DEFAULTS = { countdown = 2.0, mode = "countdown", channel = { type = "SAY", sector = 1 }, whispers = {}, recent = {},
                   pos = "right", button = "R4" }
local TOP = { "Say", "Party", "Guild", "Whisper", "Friends", "Recent", "World", "Options" }  -- = service/ring.py
local SUB_SLOTS = 8
local OPTIONS = { { "2 s", "countdown", 2 }, { "3 s", "countdown", 3 }, { "5 s", "countdown", 5 },
                  { "Wait for me", "wait" }, { "Send immediately", "immediate" } }
local MAX_PEOPLE = 8
-- WoW words from ~/my-steam-deck-gets-me/service/names.txt (copied in when the addon is built; used as alternatives)
local TERMS = { "Deadmines", "Scarlet Monastery", "Blackrock Depths", "Blackrock Spire", "Molten Core", "Crossroads", "Stratholme", "Ironforge", "Hinterlands", "Zul'Farrak", "Onyxia", "Stockades", "Stormwind", "Ashenvale", "Stranglethorn", "Thunder Bluff", "Linen Cloth", "Silk Cloth", "Thorium Ore", "Arcane Crystal", "Arcanite Bar", "Heavy Leather Ball", "LFM", "LF2M", "WTS", "DPS", "AFK", "brb", "ty", "lol", "Wailing Caverns", "Ragefire Chasm", "Shadowfang Keep", "Blackfathom Deeps", "Gnomeregan", "Razorfen Kraul", "Razorfen Downs", "Uldaman", "Maraudon", "Sunken Temple", "Dire Maul", "Scholomance", "Zul'Gurub", "Blackwing Lair", "Ahn'Qiraj", "Naxxramas", "Orgrimmar", "Undercity", "Darnassus", "Elwynn Forest", "Westfall", "Redridge", "Duskwood", "Wetlands", "Arathi Highlands", "Hillsbrad", "Alterac Valley", "Warsong Gulch", "Arathi Basin", "Badlands", "Searing Gorge", "Burning Steppes", "Swamp of Sorrows", "Blasted Lands", "Tanaris", "Feralas", "Desolace", "Thousand Needles", "Dustwallow Marsh", "Un'Goro Crater", "Silithus", "Winterspring", "Felwood", "Azshara", "Eastern Plaguelands", "Western Plaguelands", "Barrens", "Durotar", "Mulgore", "Teldrassil", "Darkshore", "Stonetalon", "Booty Bay", "Gadgetzan", "Tarren Mill", "Southshore", "Everlook", "Runecloth", "Mageweave", "Mithril Ore", "Black Lotus", "Devilsaur Leather", "Elixir of the Mongoose", "Major Healing Potion", "Flask of Titans", "Righteous Orb", "Lionheart Helm", "WTB", "LFG", "OOM", "CC", "AoE", "HoT", "GZ", "gratz", "inc", "Stormwind City", "Thunder Bluff", "Ratchet", "Menethil Harbor", "Auberdine", "Astranaar", "Theramore", "Sentinel Hill", "Lakeshire", "Darkshire", "Goldshire", "Kharanos", "Brill", "Razor Hill", "Sen'jin Village", "Bloodhoof Village", "Camp Taurajo", "Brackenwall Village", "Light's Hope Chapel", "Cenarion Hold", "Thorium Point", "Kargath", "Aerie Peak", "Revantusk Village", "Nijel's Point", "Feathermoon Stronghold", "Splintertree Post", "Freewind Post", "Hammerfall", "Refuge Pointe", "Stonard", "Grom'gol", "Chillwind Camp", "Upper Blackrock Spire", "Lower Blackrock Spire", "UBRS", "LBRS", "BRD", "BWL", "ZG", "AQ", "AQ20", "AQ40", "Naxx", "MC", "SFK", "RFC", "WC", "BFD", "SM", "ZF", "Mara", "Strat", "Scholo", "Ony", "DM", "Ragnaros", "Nefarian", "Hakkar", "C'Thun", "Kel'Thuzad", "Van Cleef", "Baron Rivendare", "Rend Blackhand", "Drakkisath", "Ossirian", "Majordomo", "Arugal", "Paladin", "Shaman", "Warlock", "Druid", "Rogue", "Hunter", "Priest", "Warrior", "Tauren", "Troll", "Orc", "Gnome", "Dwarf", "Night Elf", "Wool Cloth", "Copper Ore", "Tin Ore", "Iron Ore", "Gold Ore", "Silver Ore", "Dark Iron Ore", "Copper Bar", "Iron Bar", "Mithril Bar", "Thorium Bar", "Light Leather", "Medium Leather", "Heavy Leather", "Thick Leather", "Rugged Leather", "Peacebloom", "Silverleaf", "Earthroot", "Mageroyal", "Briarthorn", "Swiftthistle", "Bruiseweed", "Stranglekelp", "Kingsblood", "Liferoot", "Fadeleaf", "Goldthorn", "Khadgar's Whisker", "Sungrass", "Firebloom", "Gromsblood", "Dreamfoil", "Plaguebloom", "Golden Sansam", "Mountain Silversage", "Icecap", "Essence of Fire", "Essence of Earth", "Essence of Water", "Essence of Undeath", "Soul Shard", "Hearthstone", "Healing Potion", "Mana Potion", "Greater Healing Potion", "Superior Healing Potion", "Major Mana Potion", "Free Action Potion", "Linen Bandage", "Heavy Runecloth Bandage", "Felcloth", "Moonroot", "Star Ruby", "LF1M", "LF3M", "WTT", "OOM", "DoT", "HoT", "AoE", "rez", "aggro", "buff", "debuff", "nerf", "kiting", "pug" }
-- words speech recognition often swaps (both directions are offered)
local SOUNDALIKE = { { "need", "neat" }, { "tank", "thank" }, { "mob", "mock" }, { "mob", "mop" }, { "pull", "pool" },
  { "heal", "heel" }, { "heals", "heels" }, { "buff", "both" }, { "buff", "bluff" }, { "roll", "role" },
  { "rogue", "rouge" }, { "rogue", "rope" }, { "patrol", "petrol" }, { "lol", "lord" }, { "gratz", "grats" },
  { "wipe", "whip" }, { "wiped", "whipped" }, { "aggro", "agro" }, { "add", "ad" }, { "adds", "ads" },
  { "mana", "manna" }, { "loot", "lute" }, { "quest", "quests" }, { "group", "groups" }, { "raid", "rate" },
  { "three", "free" }, { "three", "tree" }, { "inv", "inf" }, { "brb", "bib" }, { "afk", "a few k" }, { "ty", "tie" }, { "np", "MP" }, { "tonight", "to night" } }
local DB

local function say(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffMy Steam Deck Gets Me:|r " .. msg) end

local function note(msg)                       -- diagnostic log: WowVoiceDB.log (saved on /reload)
  if not DB then return end
  DB.log = DB.log or {}
  table.insert(DB.log, date("%H:%M:%S") .. string.format(".%03d ", (GetTime() % 1) * 1000) .. msg)
  while #DB.log > 2000 do table.remove(DB.log, 1) end    -- a whole evening (400 lines lost the 2026-12-07 case)
end

do -- record every Lua error, then pass it on as usual
  local orig = geterrorhandler()
  seterrorhandler(function(msg, ...)
    note("LUA ERROR: " .. tostring(msg) .. " | " .. (debugstack(2, 6, 0) or ""):gsub("\n", " / "))
    return orig(msg, ...)
  end)
end

------------------------------------------------------------------ channels and people
-- Battleground chat is "INSTANCE_CHAT" (/i) on this client. ChatTypeInfo still lists the old "BATTLEGROUND" type,
-- but SendChatMessage drops messages sent with it without an error, so INSTANCE_CHAT wins whenever it exists.
local BG_TYPE = ChatTypeInfo and ChatTypeInfo["INSTANCE_CHAT"] and "INSTANCE_CHAT"
                or (ChatTypeInfo and ChatTypeInfo["BATTLEGROUND"] and "BATTLEGROUND") or "INSTANCE_CHAT"

local function inBattleground()
  local _, kind = IsInInstance()
  return kind == "pvp" or (UnitInBattleground and UnitInBattleground("player") ~= nil)
end

local function inGroup()
  return (IsInGroup and IsInGroup()) or (GetNumGroupMembers and GetNumGroupMembers() > 0) or UnitExists("party1")
end

local function short(name) return name and (Ambiguate and Ambiguate(name, "none") or name:gsub("%-.*", "")) end

local function remember(list, name)            -- newest first, no duplicates, no self
  if not (name and name:find("^bn:")) then name = short(name) end   -- "bn:BattleTag#1234" = a Battle.net friend
  if not name or name == "" or name == UnitName("player") then return end
  for i = #list, 1, -1 do if list[i] == name then table.remove(list, i) end end
  table.insert(list, 1, name)
  while #list > 20 do table.remove(list) end
end

local function channelLabel(ch)
  if not ch then return "?" end
  if ch.type == "WHISPER" then return "To " .. (ch.target or "?") end
  if ch.type == "BN_WHISPER" then return "To " .. (ch.label or "?") end
  if ch.type == "CHANNEL" then return (ch.label or ("Channel " .. tostring(ch.target))) end
  if ch.type == "INSTANCE_CHAT" or ch.type == "BATTLEGROUND" then return "Battleground" end
  if ch.type == "NONE" then return "(nobody)" end
  return ch.type:sub(1, 1) .. ch.type:sub(2):lower()
end

local function channelColor(ch)
  local key = ch.type == "CHANNEL" and ("CHANNEL" .. tostring(ch.target)) or (ch.type == "BN_WHISPER" and "BN_WHISPER") or ch.type
  local info = ChatTypeInfo and (ChatTypeInfo[key] or ChatTypeInfo[ch.type])
  if info then return info.r, info.g, info.b end
  return 1, 1, 1
end

-- sub-ring contents: { label, action } lists (max 8)
local function requestFriends()                       -- WoW loads the list only when asked
  if C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends) elseif ShowFriends then pcall(ShowFriends) end
end

local function friendsList()                           -- online first, then offline (greyed out)
  local online, offline = {}, {}
  local n = C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetNumFriends() or 0
  for i = 1, n do
    local info = C_FriendList.GetFriendInfoByIndex(i)
    if info and info.name then
      local item = { short(info.name), { type = "WHISPER", target = short(info.name) }, not info.connected }
      table.insert(info.connected and online or offline, item)
    end
  end
  -- Battle.net friends: playing WoW on this realm -> whisper the character; otherwise a Battle.net whisper
  local bn = BNGetNumFriends and BNGetNumFriends() or 0
  for i = 1, bn do
    local acc = C_BattleNet and C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
    if acc then
      local game = acc.gameAccountInfo or {}
      local name = (acc.accountName and acc.accountName ~= "" and acc.accountName) or acc.battleTag or "?"
      name = name:gsub("#%d+$", "")
      local item
      if game.isOnline and game.clientProgram == "WoW" and game.characterName and game.characterName ~= ""
         and (not game.realmName or game.realmName == GetRealmName()) then
        item = { game.characterName, { type = "WHISPER", target = game.characterName }, false }
      else
        item = { name, { type = "BN_WHISPER", target = acc.bnetAccountID, label = name }, not acc.isOnline }
      end
      table.insert(acc.isOnline and online or offline, item)
    end
  end
  for _, item in ipairs(offline) do table.insert(online, item) end
  local found = "friends: " .. n .. " characters, " .. bn .. " Battle.net"   -- (read every second: log changes only)
  if found ~= OPTIONS.friendsNote then OPTIONS.friendsNote = found; note(found) end
  return online
end

local function peopleList(list)
  local out = {}
  for _, name in ipairs(list) do
    table.insert(out, { name, { type = "WHISPER", target = name } })
    if #out >= SUB_SLOTS then break end
  end
  return out
end

-- Battle.net friends in the whisper history are kept as "bn:BattleTag#1234" (their account ID changes between sessions)
-- and found again in the friends list when the menu opens: a pick sends a Battle.net whisper, like WoW's own reply.
local function bnFriend(tag)
  for i = 1, (BNGetNumFriends and BNGetNumFriends() or 0) do
    local acc = C_BattleNet and C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
    if acc and acc.battleTag == tag then return acc end
  end
end

local function bnItem(entry)
  local tag = entry:sub(4)
  local acc = bnFriend(tag)
  local name = acc and acc.accountName and acc.accountName ~= "" and acc.accountName or tag
  name = name:gsub("#%d+$", "")
  if not acc then return { name, { type = "BN_WHISPER", label = name }, true } end   -- no longer a friend: greyed
  return { name, { type = "BN_WHISPER", target = acc.bnetAccountID, label = name }, not acc.isOnline }
end

-- Whisper sub-ring, like WoW's own whispering (user's rule, 2026-11-30):
--   1. your target, if you can whisper them (overrules everything; not saved);
--   2. the /r person = whoever whispered you last (DB.whisperFrom); answering somebody else doesn't change it;
--   3. everybody else you whispered with, newest use first (in or out, characters and Battle.net friends).
local function whisperKey(name)
  if not name then return nil end
  if name:find("^bn:") then return name:lower() end
  return (short(name) or name):gsub("%-.*", ""):lower()
end

local function whisperItem(name)
  if name:find("^bn:") then return bnItem(name) end
  return { name, { type = "WHISPER", target = name } }
end

local function whisperList()
  local out, target = {}, nil
  if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player")
     and UnitFactionGroup("target") == UnitFactionGroup("player") then
    target = GetUnitName("target", true)
    table.insert(out, { short(target) .. "\n(target)", { type = "WHISPER", target = target } })
  end
  local targetKey, replyKey = whisperKey(target), whisperKey(DB.whisperFrom)
  if DB.whisperFrom and replyKey ~= targetKey then table.insert(out, whisperItem(DB.whisperFrom)) end
  for _, name in ipairs(DB.whispers) do
    if #out >= SUB_SLOTS then break end
    local k = whisperKey(name)
    if k ~= targetKey and k ~= replyKey then table.insert(out, whisperItem(name)) end
  end
  return out
end

local function worldList()
  local out, t = {}, { GetChannelList() }
  for i = 1, #t, 3 do
    local id, name, disabled = t[i], t[i + 1], t[i + 2]
    if id and name and not disabled then
      table.insert(out, { id .. ". " .. name, { type = "CHANNEL", target = id, label = name } })
    end
    if #out >= SUB_SLOTS then break end
  end
  return out
end

local function targetName() return UnitExists("target") and UnitIsPlayer("target") and UnitName("target") end

local COMMANDS = {   -- run inside the tool's key press (a hardware event)
  { "Reload UI", function() ReloadUI() end },
  { "Invite target", function()
      local n = targetName()
      if not n then say("no player targeted") return end
      if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(n) else InviteUnit(n) end
    end },
  { "Add friend", function()
      local n = targetName()
      if not n then say("no player targeted") return end
      C_FriendList.AddFriend(n)
    end },
  { "Roll", function() RandomRoll(1, 100) end },
  { "Ready check", function() DoReadyCheck() end },
  { "Leave group", function() if C_PartyInfo and C_PartyInfo.LeaveParty then C_PartyInfo.LeaveParty() else LeaveParty() end end },
}

------------------------------------------------------------------ the dictation box
local pendingChannel, pendingAt                -- channel picked in the ring for the next box
local corr, ind, correctionKey                -- made further down; the box's scripts use them
local box = CreateFrame("EditBox", "WowVoiceBox", UIParent)   -- own frame (InputBoxTemplate indented oddly)
box:SetAutoFocus(false)
box:SetMaxLetters(255)
box:SetHeight(28)
box:SetFrameStrata("DIALOG")
box:SetFontObject(ChatFontNormal)
box:SetMultiLine(true)                                 -- long dictations wrap; the box grows upwards
box:Hide()
do
  local bg = box:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.06, 0.045, 0.035, 0.92)
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 },
                       { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
    local t = box:CreateTexture(nil, "BORDER")
    t:SetColorTexture(0.62, 0.45, 0.17, 1)                    -- aged gold, like the wheel
    t:SetPoint(e[1]); t:SetPoint(e[2])
    if e[3] == 1 then t:SetWidth(1.5) else t:SetHeight(1.5) end
  end
end
local header = box:CreateFontString(nil, "OVERLAY", "ChatFontNormal")  -- "Party:" inside the box, like WoW's
header:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -7)
local BOX_MIN, BOX_LINES = 28, 6                        -- one line … at most 6 lines, then it scrolls
local measure = box:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
measure:SetWordWrap(true)
measure:SetNonSpaceWrap(true)
measure:SetJustifyH("LEFT")
measure:Hide()
local boxInset = 14
-- Countdown bar: sits on the box's top edge (one unit with it): dark track + aged-gold frame, glossy fill
-- (Media/bar_fill, tinted gold → ember red at the end) with a spark at its tip.
local BOX_MEDIA = "Interface\\AddOns\\MySteamDeckGetsMe\\Media\\"
local bar = CreateFrame("StatusBar", nil, box)
bar:SetStatusBarTexture(BOX_MEDIA .. "bar_fill")
bar:SetMinMaxValues(0, 1)
bar:SetHeight(6)
bar:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 2, 1.5)
bar:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -2, 1.5)
do
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("TOPLEFT", -2, 2); track:SetPoint("BOTTOMRIGHT", 2, -1.5)
  track:SetColorTexture(0.06, 0.045, 0.035, 0.95)
  local function line(p1, p2, x, y, horizontal)
    local t = bar:CreateTexture(nil, "BORDER")
    t:SetColorTexture(0.62, 0.45, 0.17, 1)
    t:SetPoint(p1, track, p1); t:SetPoint(p2, track, p2)
    if horizontal then t:SetHeight(1.5) else t:SetWidth(1.5) end
  end
  line("TOPLEFT", "TOPRIGHT", 0, 0, true)
  line("TOPLEFT", "BOTTOMLEFT", 0, 0, false)
  line("TOPRIGHT", "BOTTOMRIGHT", 0, 0, false)
end
local spark = bar:CreateTexture(nil, "OVERLAY")
spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
spark:SetBlendMode("ADD")
spark:SetSize(14, 22)
bar:Hide()
-- The hint above the box: a tooltip pill like the wheel's labels, with button glyphs.
local tip = CreateFrame("Frame", nil, box, BackdropTemplateMixin and "BackdropTemplate" or nil)
tip:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16,
                  edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
tip:SetBackdropColor(0.05, 0.04, 0.03, 0.92)
tip:SetBackdropBorderColor(0.62, 0.45, 0.17, 1)
tip:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 12)  -- grows to the right: never off the screen
local tipText = tip:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
tipText:SetPoint("LEFT", tip, "LEFT", 10, 0)
tipText:SetShadowOffset(1, -1)
local function G(name) return "|T" .. BOX_MEDIA .. "glyph_" .. name .. ":16:16|t" end
local KEYS = G("a") .. " Send     " .. G("b") .. " Drop     " .. G("y") .. " Edit"
local tipStatus, tipWidth = "", 0
local function setTip(statusText, keys, measure)
  -- statusText: coloured lead ("Sending in %.1f s"); measure = widest version, so the pill doesn't jitter
  local function join(a) return (a ~= "" and keys) and (a .. "     " .. keys) or (a ~= "" and a or (keys or "")) end
  tipText:SetText(join(measure or statusText))
  tipWidth = tipText:GetStringWidth()
  tip:SetSize(tipWidth + 22, math.max(26, tipText:GetStringHeight() + 12))
  tipText:SetText(join(statusText))
  tip:Show()
end
local KEYS_FIGHT = G("a") .. " Send     " .. G("b") .. " Drop"   -- the fight route has no Edit (see "fight route")
local boxChannel
local deadline, total, barMode
local combatShown = false                              -- the box only SHOWS a text the fight route is collecting
local function keysHint() return combatShown and KEYS_FIGHT or KEYS end

local function fitBox()                                -- height follows the wrapped text (grows upwards)
  local w = box:GetWidth() - boxInset - 8
  if w <= 0 then return end
  measure:SetWidth(w)
  measure:SetText((box:GetText() or "") ~= "" and box:GetText() or "X")
  local lineH = select(2, ChatFontNormal:GetFont()) or 14
  local h = math.min(measure:GetStringHeight(), lineH * BOX_LINES + 4)
  box:SetHeight(math.max(BOX_MIN, math.ceil(h) + 14))
end

local function placeBox()                              -- where WoW's own chat input box sits; grows upwards
  box:ClearAllPoints()
  local eb = ChatFrame1EditBox
  if eb and eb:GetNumPoints() > 0 then
    box:SetPoint("BOTTOMLEFT", eb, "BOTTOMLEFT", 0, 0)
    box:SetPoint("BOTTOMRIGHT", eb, "BOTTOMRIGHT", 0, 0)
    box:SetHeight(BOX_MIN)
  else
    local cf = DEFAULT_CHAT_FRAME or ChatFrame1
    box:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -2, -6)
    box:SetWidth(math.max(320, cf:GetWidth()))
    box:SetHeight(28)
  end
end

local function closeBox(why)
  if corr then corr:Hide() end
  box:ClearFocus()
  box:Hide()
  bar:Hide()
  deadline, barMode = nil, nil
  if combatShown then box:EnableGamePadButton(true) end   -- the fight route lent the buttons to WoW's bindings
  combatShown = false
  if why then note("box closed: " .. why) end
end

local function setBoxChannel(ch)                       -- where the box sends; a wheel pick moves a waiting text
  boxChannel = ch
  header:SetText(channelLabel(ch) .. ":")
  header:SetTextColor(channelColor(ch))
  box:SetFontObject(ChatFontNormal)                     -- font first: it would reset the colour
  boxInset = header:GetStringWidth() + 14
  box:SetTextInsets(boxInset, 8, 7, 7)
  box:SetTextColor(channelColor(ch))
end

local function showBox(text, channel)                  -- the visible box, with the text already in it
  placeBox()
  setBoxChannel(channel or DB.channel or { type = "SAY", sector = 1 })
  setTip("", G("a") .. " Send     " .. G("b") .. " Drop")
  box:SetText(text or "")
  box:Show()
  box:SetFocus()
  box:SetCursorPosition(#(text or ""))
  if ind then ind:Hide() end
  note("box open: " .. channelLabel(boxChannel) .. (text and text ~= "" and (" (" .. #text .. " letters)") or ""))
end

-- The CATCHER (2026-12-07): the tool's letters first land in an invisible text field, and the box only appears
-- with the whole text in it. The catcher takes no controller buttons (bags, B, A stay WoW's), and it takes the
-- focus back if a window steals it while letters are still coming: letters typed while NO text field has focus
-- are key presses, and "May I join the party" once opened the map, the group finder, talents... (02:38).
local catcher = CreateFrame("EditBox", "WowVoiceCatcher", UIParent)
catcher:SetAutoFocus(false)
catcher:SetMaxLetters(255)
catcher:SetFontObject(ChatFontNormal)
catcher:SetSize(200, 20)
catcher:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
catcher:SetAlpha(0)                                    -- shown (it must be, to have the focus), never seen
catcher:Hide()
local catching, catchSerial, catchSteals = false, 0, 0

local function adoptCatch(why)                         -- the letters are in: show the box with them
  if not catching then return false end
  catching = false
  local text = catcher:GetText() or ""
  catcher:ClearFocus()
  catcher:Hide()
  note("caught " .. #text .. " letters (" .. why .. ")" .. (catchSteals > 0 and (", focus taken back " .. catchSteals .. "x") or ""))
  if text ~= "" then showBox(text) end
  return true
end

local function openBox()
  if box:IsShown() then                                -- already open: the tool adds to it (focus first)
    if not combatShown and not box:HasFocus() then box:SetFocus() end
    return
  end
  if catching then return end
  catching, catchSteals = true, 0
  catchSerial = catchSerial + 1
  local serial = catchSerial
  catcher:SetText("")
  catcher:Show()
  catcher:SetFocus()
  note("catching letters (box opens with them)")
  C_Timer.After(4, function()                          -- the tool never typed (or never said it finished)
    if catching and catchSerial == serial then adoptCatch("no end signal") end
  end)
end

catcher:SetScript("OnTextChanged", function(self)
  if not catching then return end
  catchSerial = catchSerial + 1
  local serial = catchSerial
  C_Timer.After(1.2, function()                        -- normally F5/F6 come right after the last letter
    if catching and catchSerial == serial then adoptCatch("quiet 1.2 s") end
  end)
end)
catcher:SetScript("OnEditFocusLost", function(self)
  if not catching or (WowVoiceRing and WowVoiceRing:IsShown()) then return end   -- (the ring took it: see openRing)
  catchSteals = catchSteals + 1
  if catchSteals <= 6 then self:SetFocus() end          -- a window took the focus: take it back (not forever)
end)
catcher:SetScript("OnEscapePressed", function()
  if catching then catching = false; catcher:ClearFocus(); catcher:Hide(); note("catcher: Esc, dropped") end
end)
catcher:SetScript("OnEnterPressed", function() adoptCatch("Enter") end)

-- Sending. WoW 12 blocks SendChatMessage from addon code during a fight (ADDON_ACTION_BLOCKED, 2026-12-07:
-- six messages lost in Deadmines). Dictations made in a fight go the fight route (secure macro, below); a text
-- that was already waiting when the fight started can't: it is HELD and sent the moment the fight ends.
local sending, sendBlocked = false, false              -- set by ADDON_ACTION_BLOCKED during our own call
local held = {}                                        -- { text =, ch = } each, waiting for the fight to end

local function sendNow(text, ch)
  sending, sendBlocked = true, false
  local ok, err
  if ch.type == "BN_WHISPER" then
    ok, err = pcall(BNSendWhisper, ch.target, text)
  elseif ch.type == "WHISPER" or ch.type == "CHANNEL" then
    ok, err = pcall(SendChatMessage, text, ch.type, nil, ch.target)
  else
    ok, err = pcall(SendChatMessage, text, ch.type)
  end
  sending = false
  if ok and sendBlocked then return false, "BLOCKED by WoW" end
  return ok, err
end

local function holdForFight(text, ch)
  table.insert(held, { text = text, ch = ch })
  closeBox("held until the fight ends")
  say("|cffffd100In a fight WoW doesn't let addons send this. It goes out when the fight ends:|r " .. text)
end

local function sendBox(why)
  if not box:IsShown() then return end                  -- discarded with Esc, or already sent
  local text = strtrim((box:GetText() or ""):gsub("\n", " "))
  if text == "" then closeBox("empty"); return end
  local ch = boxChannel or DB.channel
  if ch.type == "BATTLEGROUND" and BG_TYPE ~= "BATTLEGROUND" then ch = { type = BG_TYPE, sector = 2 } end
  if ch.type == "NONE" then say("no recipient picked: not sent"); closeBox("no recipient"); return end
  if ch.type == "BN_WHISPER" and not ch.target then
    say("|cffff8060" .. (ch.label or "that friend") .. " isn't in your Battle.net friends any more: not sent|r")
    closeBox("no Battle.net friend"); return
  end
  if InCombatLockdown() then                           -- don't even try: WoW would block it and show its error
    note("send (" .. why .. ") to " .. channelLabel(ch) .. " in a fight: held")
    holdForFight(text, ch)
    return
  end
  local ok, err = sendNow(text, ch)
  note((ok and "sent (" or "NOT sent (") .. why .. ") to " .. channelLabel(ch) .. " [" .. ch.type .. "]"
       .. (ok and "" or (": " .. tostring(err))))
  if ok then
    DB.channel = ch                                     -- (already the default; keeps it after a failed pick)
    closeBox()
  elseif err == "BLOCKED by WoW" then                   -- blocked outside a fight (a boss encounter?): keep it
    setTip("|cffff8060WoW blocked it|r", G("a") .. " Try again     " .. G("b") .. " Drop")
  else
    closeBox()
  end
end

local function sendHeld()                              -- the fight is over (PLAYER_REGEN_ENABLED)
  local h = table.remove(held, 1)
  if not h then return end
  local ok, err = sendNow(h.text, h.ch)
  note((ok and "sent held text to " or "held text NOT sent to ") .. channelLabel(h.ch) .. (ok and "" or (": " .. tostring(err))))
  if ok then
    say("sent after the fight to " .. channelLabel(h.ch) .. ": " .. h.text)
  elseif not box:IsShown() then                         -- /say and channels need a button press: one A does it
    showBox(h.text, h.ch)
    setTip("|cffffd100Fight over|r", G("a") .. " Send     " .. G("b") .. " Drop")
  else                                                  -- the box is busy: keep it for the next fight's end
    table.insert(held, 1, h)
    return
  end
  if held[1] then C_Timer.After(1.5, sendHeld) end      -- the next one (WoW throttles a burst of lines)
end

box:SetScript("OnEnterPressed", function() sendBox("enter") end)
box:SetScript("OnTextChanged", function(self)
  local t = self:GetText() or ""
  if t:find("\n") then self:SetText((t:gsub("\n", " "))) return end   -- chat messages are one line
  fitBox()
end)
box:SetScript("OnEscapePressed", function() closeBox("esc") end)
-- The controller's buttons go to the game, not to text fields: while the box is open it takes them itself.
-- A = send, B = discard; other buttons do nothing while the box is open (a few seconds).
box:EnableGamePadButton(true)
box:SetScript("OnGamePadButtonDown", function(_, button)
  note("pad " .. tostring(button) .. " in box" .. (corr and corr:IsShown() and " (correction)" or ""))
  if corr and corr:IsShown() then correctionKey(button) return end
  if button == "PAD1" then sendBox("A")
  elseif button == "PAD2" then closeBox("B") end
end)

bar:SetScript("OnUpdate", function()
  if barMode ~= "countdown" then return end
  local left = deadline - GetTime()
  if left <= 0 then left = 0 end                        -- the tool presses "send" right about now
  local f = left / total
  bar:SetValue(f)
  local w = bar:GetWidth()
  spark:SetPoint("CENTER", bar, "LEFT", w * f, 0)
  spark:SetShown(f > 0.01)
  local e = f < 0.3 and (1 - f / 0.3) or 0              -- gold, warming to ember red in the last 30 %
  bar:SetStatusBarColor(1, 0.78 - 0.42 * e, 0.22 - 0.07 * e)
  tipText:SetText(("|cffffd100Sending in %.1f s|r     "):format(left) .. keysHint())
end)

local function startCountdown()
  if not box:IsShown() then return end
  if DB.mode == "wait" then
    barMode = "wait"
    bar:Hide()
    setTip("|cff5ee05eReady|r", keysHint())
    return
  else
    total = DB.countdown
    deadline, barMode = GetTime() + total, "countdown"
    bar:SetValue(1)
    setTip("|cffffd100Sending in 0.0 s|r", keysHint(), "|cffffd100Sending in 00.0 s|r")
  end
  bar:Show()
end

local function stopBarForCorrection()
  if not box:IsShown() then return end
  barMode = "correction"
  bar:Hide()
  setTip("|cffffd100Correcting…|r")
end

------------------------------------------------------------------ in-game indicator (listening / transcribing)
ind = CreateFrame("Frame", "WowVoiceIndicator", UIParent)
ind:SetFrameStrata("DIALOG")
ind:Hide()
local indPlate = ind:CreateTexture(nil, "BACKGROUND")   -- Media/status_*: card with a round icon well (left)
indPlate:SetAllPoints()
local indIcon = ind:CreateTexture(nil, "ARTWORK")
indIcon:SetTexture("Interface\\AddOns\\MySteamDeckGetsMe\\Media\\icon_round")  -- the icon's round centre, cut to fit the well
local indDot = ind:CreateTexture(nil, "OVERLAY")
local indText = ind:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
indText:SetShadowOffset(1.5, -1.5)
indText:SetJustifyH("LEFT")
local indSub = ind:CreateFontString(nil, "OVERLAY", "GameFontHighlight")   -- "to" (plain)
indSub:SetShadowOffset(1, -1)
indSub:SetJustifyH("LEFT")
indSub:SetTextColor(0.85, 0.8, 0.7)
local indPill = CreateFrame("Frame", nil, ind, BackdropTemplateMixin and "BackdropTemplate" or nil)
indPill:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16,
                      edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
indPill:SetBackdropColor(0.05, 0.04, 0.03, 0.88)
indPill:SetBackdropBorderColor(0.62, 0.45, 0.17, 1)
local indTarget = indPill:CreateFontString(nil, "OVERLAY", "GameFontHighlight")  -- the target, in its colour
indTarget:SetPoint("CENTER")
indTarget:SetShadowOffset(1, -1)
local indSince, indWhat = 0, nil
ind:SetScript("OnUpdate", function(self)
  local t = GetTime() - indSince
  if t > 20 then self:Hide() return end                -- never stays up by mistake
  indDot:SetAlpha(0.45 + 0.55 * math.abs(math.sin(t * 4)))
end)
local placeIndicator                                    -- set by the wheel's layout (same place below it)

local function indicatorDestination()
  if corr and corr:IsShown() then
    indSub:SetText("say the word again")
    indPill:Hide()
    return
  end
  local ch = DB and DB.channel
  if not ch then indSub:SetText(""); indPill:Hide() return end
  local target = channelLabel(ch):gsub("^To ", "")       -- just the target: Say, Party, Jorin, 2. Trade ...
  indSub:SetText("to")
  indTarget:SetText(target)
  indTarget:SetTextColor(channelColor(ch))
  indPill:SetSize(indTarget:GetStringWidth() + 18, indTarget:GetStringHeight() + 10)
  indPill:Show()
end

local function indicate(what)
  if what == nil then ind:Hide(); indWhat = nil return end
  if placeIndicator then placeIndicator() end
  if what ~= indWhat then indSince = GetTime() end
  indWhat = what
  if what == "listen" then
    indPlate:SetTexture("Interface\\AddOns\\MySteamDeckGetsMe\\Media\\status_listen")
    indText:SetText("Listening...")
    indText:SetTextColor(1, 0.55, 0.48)
    indDot:SetColorTexture(1, 0.25, 0.2, 1)
  elseif what == "ready" then                        -- the tool said hello: it runs
    indPlate:SetTexture("Interface\\AddOns\\MySteamDeckGetsMe\\Media\\status_work")
    indText:SetText("Voice ready")
    indText:SetTextColor(0.55, 1, 0.5)
    indDot:SetColorTexture(0.3, 1, 0.3, 1)
  else
    indPlate:SetTexture("Interface\\AddOns\\MySteamDeckGetsMe\\Media\\status_work")
    indText:SetText("Transcribing...")
    indText:SetTextColor(1, 0.8, 0.35)
    indDot:SetColorTexture(1, 0.75, 0.2, 1)
  end
  indicatorDestination()
  ind:Show()
end

------------------------------------------------------------------ correction menu (double-press R4)
-- The box's sentence as words: D-pad left/right = word, up/down = alternative (applied at once),
-- hold R4 = say that word again (the tool types it over the selected word), A = done, B = undo.
corr = CreateFrame("Frame", "WowVoiceCorrection", box)
corr:SetFrameStrata("DIALOG")
corr:Hide()
do
  local bg = corr:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.06, 0.045, 0.035, 0.94)
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 0 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0 }, { "TOPLEFT", "BOTTOMLEFT", 1 },
                       { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
    local t = corr:CreateTexture(nil, "BORDER")
    t:SetColorTexture(0.62, 0.45, 0.17, 1)
    t:SetPoint(e[1]); t:SetPoint(e[2])
    if e[3] == 1 then t:SetWidth(1.5) else t:SetHeight(1.5) end
  end
end
local corrAlts = corr:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
corrAlts:SetPoint("TOPLEFT", 12, -10)
corrAlts:SetJustifyH("LEFT")
local corrSentence = corr:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
corrSentence:SetPoint("BOTTOMLEFT", 12, 30)
corrSentence:SetPoint("RIGHT", -12, 0)
corrSentence:SetJustifyH("LEFT")
local corrHint = corr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
corrHint:SetPoint("BOTTOMLEFT", 12, 10)
corrHint:SetText("|cffd8c69a<- -> word   ·   up/down: choice   ·   hold R4: say it again   ·   A: done   ·   B: undo|r")

local words, original, sel, choice, altCache = {}, nil, 1, {}, {}

local function split(text)
  local out = {}
  for token in (text or ""):gmatch("%S+") do
    local pre, core, post = token:match("^([%p]*)(.-)([%p]*)$")
    if core == "" then pre, core, post = "", token, "" end
    table.insert(out, { pre = pre, core = core, post = post })
  end
  return out
end

local function join(list)
  local parts = {}
  for _, w in ipairs(list) do if w.core ~= "" then table.insert(parts, w.pre .. w.core .. w.post) end end
  return table.concat(parts, " ")
end

local function lev(a, b)
  local la, lb = #a, #b
  if la == 0 then return lb end
  if lb == 0 then return la end
  local prev = {}
  for j = 0, lb do prev[j] = j end
  for i = 1, la do
    local cur = { [0] = i }
    for j = 1, lb do
      local cost = a:byte(i) == b:byte(j) and 0 or 1
      cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
    end
    prev = cur
  end
  return prev[lb]
end

local guildNames = {}
local function nameSources()
  local seen, out = {}, {}
  local function add(n)
    n = short(n)
    if n and n ~= "" and not seen[n:lower()] then seen[n:lower()] = true; table.insert(out, n) end
  end
  for _, n in ipairs(DB.whispers) do if not n:find("^bn:") then add(n) end end   -- (friends come via friendsList)
  for _, n in ipairs(DB.recent) do add(n) end
  for _, item in ipairs(friendsList()) do add(item[1]); if item[2].target and item[2].type == "WHISPER" then add(item[2].target) end end
  for _, n in ipairs(guildNames) do add(n) end
  local unit = IsInRaid() and "raid" or "party"
  for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do add(UnitName(unit .. i)) end
  for _, t in ipairs(TERMS) do if not t:find(" ") then add(t) end end
  return out
end

local function alternatives(core)
  local key = core:lower()
  if altCache[key] then return altCache[key] end
  local list, seen = {}, {}
  local function add(w) if w and w ~= "" and not seen[w:lower()] then seen[w:lower()] = true; table.insert(list, w) end end
  add(core)
  local learned = DB.learned and DB.learned[key]
  if learned then
    local sorted = {}
    for w, n in pairs(learned) do table.insert(sorted, { w, n }) end
    table.sort(sorted, function(a, b) return a[2] > b[2] end)
    for _, it in ipairs(sorted) do add(it[1]) end
  end
  for _, pair in ipairs(SOUNDALIKE) do
    if pair[1] == key then add(pair[2]) elseif pair[2] == key then add(pair[1]) end
  end
  if #key >= 3 then
    local scored = {}
    for _, n in ipairs(nameSources()) do
      local d = lev(key, n:lower())
      local limit = #key >= 7 and 3 or (#key >= 4 and 2 or 1)
      if d > 0 and d <= limit then table.insert(scored, { n, d }) end
    end
    table.sort(scored, function(a, b) return a[2] < b[2] end)
    for i = 1, math.min(4, #scored) do add(scored[i][1]) end
  end
  if core:sub(1, 1):match("%l") then add(core:sub(1, 1):upper() .. core:sub(2)) end
  add("(remove word)")
  altCache[key] = list
  return list
end

local function drawCorrection()
  local shown = {}
  for i, w in ipairs(words) do
    local text = w.pre .. (w.core == "" and "|cff888888(removed)|r" or w.core) .. w.post
    if i == sel then text = "|cffffd765[" .. text .. "]|r" end
    table.insert(shown, text)
  end
  corrSentence:SetText(table.concat(shown, " "))
  local w = words[sel]
  local lines = {}
  if w then
    local alts = alternatives(w.base)
    for i, a in ipairs(alts) do
      if i == (choice[sel] or 1) then table.insert(lines, "|cffffd765> " .. a .. "|r")
      else table.insert(lines, "|cffcfc4a8  " .. a .. "|r") end
    end
  end
  corrAlts:SetText(table.concat(lines, "\n"))
  local h = corrAlts:GetStringHeight() + corrSentence:GetStringHeight() + 64
  corr:SetHeight(math.max(110, h))
end

local function correctionOpen() return corr:IsShown() end

local function openCorrection()
  if not box:IsShown() then return end
  stopBarForCorrection()
  original = box:GetText()
  words = split(original)
  if #words == 0 then return end
  for _, w in ipairs(words) do w.base = w.core end
  sel, choice, altCache = 1, {}, {}
  corr:ClearAllPoints()
  corr:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 30)
  corr:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", 0, 30)
  drawCorrection()
  corr:Show()
  box:SetFocus()
  note("correction open: " .. #words .. " words")
end

local function applyChoice()
  local w = words[sel]
  local alts = alternatives(w.base)
  local a = alts[choice[sel] or 1]
  w.core = a == "(remove word)" and "" or a
  box:SetText(join(words))
  drawCorrection()
end

correctionKey = function(button)
  if button == "PADDLEFT" then sel = math.max(1, sel - 1); drawCorrection()
  elseif button == "PADDRIGHT" then sel = math.min(#words, sel + 1); drawCorrection()
  elseif button == "PADDUP" or button == "PADDDOWN" then
    local n = #alternatives(words[sel].base)
    local c = (choice[sel] or 1) + (button == "PADDDOWN" and 1 or -1)
    choice[sel] = (c - 1) % n + 1
    applyChoice()
  elseif button == "PAD1" then                         -- A: done; remember what was corrected
    DB.learned = DB.learned or {}
    for _, w in ipairs(words) do
      if w.core ~= w.base and w.core ~= "" then
        local k = w.base:lower()
        DB.learned[k] = DB.learned[k] or {}
        DB.learned[k][w.core] = (DB.learned[k][w.core] or 0) + 1
        local n, least, leastKey = 0, math.huge, nil      -- at most 4 suggestions per word
        for alt, c in pairs(DB.learned[k]) do n = n + 1; if c < least then least, leastKey = c, alt end end
        if n > 4 and leastKey ~= w.core then DB.learned[k][leastKey] = nil end
        note("learned: " .. w.base .. " -> " .. w.core)
      end
    end
    corr:Hide()
    setTip("|cff5ee05eReady|r", KEYS)                  -- back in the box: Y edits again
    box:SetFocus()
  elseif button == "PAD2" then                         -- B: undo all corrections
    box:SetText(original or box:GetText())
    corr:Hide()
    setTip("|cff5ee05eReady|r", KEYS)                  -- back in the box: Y edits again
    box:SetFocus()
  end
end

local function replaceBegin()                           -- the tool will type the word said again
  ind:Hide()
  if not correctionOpen() then return end
  local pos = 0
  for i = 1, sel - 1 do
    local w = words[i]
    if w.core ~= "" then pos = pos + #(w.pre .. w.core .. w.post) + 1 end
  end
  local w = words[sel]
  local startPos = pos + #w.pre
  box:SetFocus()
  box:HighlightText(startPos, startPos + #w.core)
  box:SetCursorPosition(startPos + #w.core)
  box:HighlightText(startPos, startPos + #w.core)
end

local function replaceDone()
  ind:Hide()
  if not correctionOpen() then return end
  local fresh = split(box:GetText())
  local w = words[sel]
  local new = fresh[sel] and fresh[sel].core or w.core
  if #fresh == #words then
    w.core = new
    altCache[w.base:lower()] = nil
    local alts = alternatives(w.base)
    local found
    for i, a in ipairs(alts) do if a == new then found = i end end
    if not found then table.insert(alts, 2, new); found = 2 end
    choice[sel] = found
  else                                                 -- the new "word" was several words: start over
    for _, x in ipairs(fresh) do x.base = x.core end
    words, choice, altCache = fresh, {}, {}
  end
  box:SetText(join(words))
  drawCorrection()
end

------------------------------------------------------------------ the ring (drawing; the tool decides the slot)
-- Look: design/handoff concept B "Recessed Stone Wedge"; artwork drawn by ~/my-steam-deck-gets-me/design/build_wheel.py
-- into Media/*.tga (512 canvas: outer radius 238, ring 210, hub 48; wedges/line point NORTH and are rotated).
local MEDIA = "Interface\\AddOns\\MySteamDeckGetsMe\\Media\\"
local WHEEL = 430                                       -- on-screen size (UI units); /wowvoice size N
local ring = CreateFrame("Frame", "WowVoiceRing", UIParent)
ring:SetFrameStrata("DIALOG")
ring:Hide()

local function layer(file, drawLayer, sub)
  local t = ring:CreateTexture(nil, drawLayer, nil, sub or 0)
  t:SetTexture(MEDIA .. file)
  t:SetPoint("CENTER")
  return t
end
local base = layer("wheel_base", "BACKGROUND")
local stone = layer("wedge_stone", "BORDER")
local defTex = layer("wedge_active", "ARTWORK", 0)      -- the ACTIVE destination: green wedge (design "A")
local selTex = layer("wedge_select", "ARTWORK", 1)
local line = layer("line", "ARTWORK", 2)
local hubTex = layer("hub", "ARTWORK", 3)
-- The right stick: WoW's own gamepad icon (part of the game, nothing to ship). R4 isn't in WoW's sets
-- (it doesn't know the Deck's back buttons), so R4 is our own badge (Media/glyph_r4).
-- The right stick "move it": our own icon (Media/stick_base + stick_cap); the cap glides left and right.
-- (WoW's gamepad-xbox1-stick-r3 shows a stick PRESS, not a move.) R4 is our own badge too (Media/glyph_r4).
local function sway(tex, amount)                       -- loop: centre -> right -> left -> centre
  local ag = tex:CreateAnimationGroup()
  local steps = { { amount, 0.35 }, { -2 * amount, 0.7 }, { amount, 0.35 } }
  for i, st in ipairs(steps) do
    local a = ag:CreateAnimation("Translation")
    a:SetOffset(st[1], 0)
    a:SetDuration(st[2])
    a:SetOrder(i)
    a:SetSmoothing("IN_OUT")
  end
  ag:SetLooping("REPEAT")
  return ag
end
local function stickIcon(parent, layer)
  local base = parent:CreateTexture(nil, layer, nil, 2)
  base:SetTexture(MEDIA .. "stick_base")
  local cap = parent:CreateTexture(nil, layer, nil, 3)
  cap:SetTexture(MEDIA .. "stick_cap")
  cap:SetPoint("CENTER", base, "CENTER")
  return base, cap
end
local hubBase, hubCap = stickIcon(ring, "OVERLAY")     -- the right stick in the middle of the wheel
hubBase:SetPoint("CENTER")
local hubSway
local hintBar = ring:CreateTexture(nil, "BACKGROUND")
hintBar:SetTexture(MEDIA .. "hintbar")
local hintRows = {}
for r = 1, 2 do
  local row = CreateFrame("Frame", nil, ring)
  row.a = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.b = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  if r == 1 then
    row.icon, row.cap = stickIcon(row, "OVERLAY")
    row.a:SetText("Use"); row.b:SetText("to aim and release to choose")
  else
    row.icon = row:CreateTexture(nil, "OVERLAY")
    row.icon:SetTexture(MEDIA .. "glyph_r4")
    row.a:SetText("Hold"); row.b:SetText("until you're done talking, then release.")
  end
  for _, fs in ipairs({ row.a, row.b }) do fs:SetTextColor(0.93, 0.84, 0.63); fs:SetShadowOffset(1, -1) end
  hintRows[r] = row
end
local hintSway
local title = ring:CreateFontString(nil, "OVERLAY", "GameFontNormal")     -- level name, above the wheel
local status = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:Hide()

local slots = {}
for i = 1, 8 do
  local s = {}
  s.icon = ring:CreateTexture(nil, "OVERLAY", nil, 1)
  s.tag = CreateFrame("Frame", nil, ring)                -- green "ACTIVE" tag under the active label
  s.tag.bg = s.tag:CreateTexture(nil, "ARTWORK")
  s.tag.bg:SetAllPoints()
  s.tag.bg:SetTexture(MEDIA .. "active_tag")
  s.tag.text = s.tag:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  s.tag.text:SetPoint("CENTER", 0, 0)
  s.tag.text:SetText("ACTIVE")
  s.tag.text:SetTextColor(0.75, 1, 0.75)
  s.tag:Hide()
  -- the label sits in a small pill: WoW's own tooltip frame (classic look, nothing to ship)
  s.pill = CreateFrame("Frame", nil, ring, BackdropTemplateMixin and "BackdropTemplate" or nil)
  s.pill:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                       edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16,
                       edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  s.pill:SetBackdropColor(0.05, 0.04, 0.03, 0.88)
  s.text = s.pill:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  s.text:SetPoint("CENTER", s.pill, "CENTER", 0, 0)
  s.text:SetShadowOffset(1, -1)
  s.text:SetShadowColor(0, 0, 0, 0.9)
  s.text:SetJustifyH("CENTER")
  slots[i] = s
end

local function layout()
  local size = (DB and DB.wheelSize) or WHEEL
  local k = size / 512
  ring:SetSize(size, size + 130 * k)
  for _, t in ipairs({ base, stone, defTex, selTex, line }) do t:SetSize(size, size) end
  hubTex:SetSize(size * 136 / 512, size * 136 / 512)     -- the hub is its own sharp 256 px texture
  ring:ClearAllPoints()
  if DB.pos == "left" then ring:SetPoint("LEFT", UIParent, "LEFT", 40, 30)
  elseif DB.pos == "center" then ring:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
  else ring:SetPoint("RIGHT", UIParent, "RIGHT", -40, 30) end
  hintBar:ClearAllPoints()
  hintBar:SetSize(size * 0.98, size * 0.98 / 8 * 2.1)          -- two lines
  hubBase:SetSize(size * 0.17, size * 0.17)
  hubCap:SetSize(size * 0.17, size * 0.17)
  -- (the hub's stick does not move; only the hint's stick does)
  hintBar:SetPoint("TOP", ring, "CENTER", 0, -size / 2 - 6 * k)
  local g = math.floor(size / 512 * 40 + 0.5)            -- icon size in the hint rows
  for r, row in ipairs(hintRows) do
    row.icon:SetSize(g, g)
    if row.cap then row.cap:SetSize(g, g) end
    row.a:ClearAllPoints(); row.icon:ClearAllPoints(); row.b:ClearAllPoints()
    row.a:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.icon:SetPoint("LEFT", row.a, "RIGHT", 4, 0)
    row.b:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row:SetSize(row.a:GetStringWidth() + g + row.b:GetStringWidth() + 8, g)
    row:ClearAllPoints()
    row:SetPoint("CENTER", hintBar, "CENTER", 0, (r == 1 and 1 or -1) * g * 0.5)
  end
  if not hintSway then hintSway = sway(hintRows[1].cap, g * 0.12) end
  title:ClearAllPoints()
  title:SetPoint("BOTTOM", ring, "CENTER", 0, size / 2 + 4 * k)
  status:ClearAllPoints()
  status:SetPoint("TOP", hintBar, "BOTTOM", 0, -2)
  for i, s in ipairs(slots) do
    local a = math.rad((i - 1) * 45)
    local cx, cy = 140 * k * math.sin(a), 140 * k * math.cos(a)
    s.icon:SetSize(50 * k, 50 * k)
    s.icon:ClearAllPoints()
    s.icon:SetPoint("CENTER", ring, "CENTER", cx, cy + 16 * k)
    s.tag:SetSize(76 * k, 19 * k)
    s.tag:ClearAllPoints()
    s.tag:SetPoint("TOP", s.pill, "BOTTOM", 0, 1 * k)
    s.pill:ClearAllPoints()
    s.pill:SetPoint("TOP", s.icon, "BOTTOM", 0, 1 * k)
  end
  -- the indicator sits below the hint bar, in the same spot whether the wheel is open or not
  placeIndicator = function()
    local hintH = size * 0.98 / 8 * 2.1
    local w = size * 0.8
    local h = w / 4                                       -- the card art is 512 x 128
    local u = h / 128                                     -- one art pixel
    ind:SetSize(w, h)
    ind:ClearAllPoints()
    ind:SetPoint("TOP", ring, "CENTER", 0, -size / 2 - 6 * k - hintH - 8 * k)
    indIcon:SetSize(86 * u, 86 * u)                      -- fills the round well (r = 44)
    indIcon:ClearAllPoints()
    indIcon:SetPoint("CENTER", ind, "LEFT", 64 * u, 0)
    indDot:SetSize(18 * u, 18 * u)
    indDot:ClearAllPoints()
    indDot:SetPoint("CENTER", ind, "LEFT", 64 * u + 32 * u, -32 * u)
    indText:ClearAllPoints()
    indText:SetPoint("BOTTOMLEFT", ind, "LEFT", 140 * u, 2 * u)
    indSub:ClearAllPoints()
    indSub:SetPoint("TOPLEFT", ind, "LEFT", 140 * u, -12 * u)
    indPill:ClearAllPoints()
    indPill:SetPoint("LEFT", indSub, "RIGHT", 6, 0)
  end
  stone:SetRotation(math.rad(45))                       -- art points north; NW = 45 deg counter-clockwise
  stone:Hide()                                          -- user: Options looks like the other sectors
end

local level, entries, highlight = "top", {}, nil       -- entries[i] = { label, value, kind, disabled, icon } or false
local SECTOR = { Whisper = 4, Friends = 5, Recent = 6, World = 7 }

local ICON = { Say = "say", Party = "party", Raid = "raid", Battleground = "battleground", Guild = "guild",
               Whisper = "whisper", Friends = "friends", Recent = "recent", World = "world", Options = "options" }

local function topEntries()
  local e = {}
  e[1] = { "Say", { type = "SAY" }, "channel", false, "say" }
  if inBattleground() then e[2] = { "Battleground", { type = BG_TYPE }, "channel", false, "battleground" }
  elseif IsInRaid() then e[2] = { "Raid", { type = "RAID" }, "channel", false, "raid" }
  else e[2] = { "Party", { type = "PARTY" }, "channel", not inGroup(), "party" } end
  e[3] = { "Guild", { type = "GUILD" }, "channel", not IsInGuild(), "guild" }
  e[4] = { "Whisper", "Whisper", "sub", false, "whisper" }
  e[5] = { "Friends", "Friends", "sub", false, "friends" }
  e[6] = { "Recent\nPeople", "Recent", "sub", false, "recent" }
  e[7] = { "World\nChats", "World", "sub", false, "world" }
  e[8] = { "Options", "Options", "sub", false, "options" }
  return e
end

local ctxState = { outdated = false }                  -- voice context (see "voice context" below)

local function subEntries(name)
  local e = {}
  if name == "Options" then
    for i, o in ipairs(OPTIONS) do e[i] = { o[1], o, "option", false, "clock" } end
    e[6] = { (ctxState.outdated and "|cffffa040Refresh context|r" or "Refresh context")
             .. "\n|cffb0a890(reloads your UI)|r",
             function() ReloadUI() end, "command", false, "commands" }   -- saves the context for the tool
    e[7] = { "Commands", "Commands", "sub", false, "commands" }   -- W, next to Back (NW)
  elseif name == "Commands" then
    for i, c in ipairs(COMMANDS) do if i <= 7 then e[i] = { c[1], c[2], "command", false, "commands" } end end
  else
    local list = {}
    if name == "Whisper" then list = whisperList()
    elseif name == "Friends" then list = friendsList()
    elseif name == "Recent" then list = peopleList(DB.recent)
    elseif name == "World" then list = worldList() end
    for i, item in ipairs(list) do
      if i <= 7 then e[i] = { item[1], item[2], "channel", item[3] or false, name == "World" and "channel" or "person" } end
    end
  end
  for i = 1, 7 do if e[i] == nil then e[i] = false end end
  e[8] = { "Back", "back", "back", false, "back" }
  return e
end

local function sameChannel(a, b)
  return a and b and a.type == b.type and tostring(a.target or "") == tostring(b.target or "")
end

local function isSelected(i, e)
  if not e then return false end
  local ch = DB.channel
  if level == "top" then return ch and ch.sector == i end
  if e[3] == "option" then
    local o = e[2]
    return DB.mode == o[2] and (o[2] ~= "countdown" or DB.countdown == o[3])
  end
  return e[3] == "channel" and sameChannel(e[2], ch)
end

local function draw()
  local activeSlot
  for i = 1, 8 do
    local s, e = slots[i], entries[i]
    local active = isSelected(i, e) and true or false
    s.tag:SetShown(active)
    if active then activeSlot = i end
    if e then
      local label = e[1]
      s.icon:SetTexture(MEDIA .. "icon_" .. (e[5] or "person"))
      s.icon:SetDesaturated(e[4] and true or false)
      s.icon:SetAlpha(e[4] and 0.45 or 1)
      s.text:SetText(label)
      s.pill:SetSize(s.text:GetStringWidth() + 18, s.text:GetStringHeight() + 10)
      if e[4] then
        s.text:SetTextColor(0.55, 0.52, 0.47); s.pill:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
      elseif i == highlight then
        s.text:SetTextColor(1, 0.98, 0.9); s.pill:SetBackdropBorderColor(1, 0.82, 0.15, 1)
      else
        s.text:SetTextColor(0.97, 0.94, 0.84); s.pill:SetBackdropBorderColor(0.62, 0.45, 0.17, 1)
      end
      s.icon:Show(); s.pill:Show()
    else
      s.icon:Hide(); s.pill:Hide(); s.tag:Hide()
    end
  end
  if activeSlot then                                    -- the green wedge on the active destination
    defTex:SetRotation(-math.rad((activeSlot - 1) * 45)); defTex:Show()
  else
    defTex:Hide()
  end
  if highlight then
    local r = -math.rad((highlight - 1) * 45)            -- WoW rotates counter-clockwise
    selTex:SetRotation(r); line:SetRotation(r)
    selTex:Show(); line:Show()
  else
    selTex:Hide(); line:Hide()
  end
  title:SetText(level == "top" and "" or (level == "Recent" and "Recent People" or level == "World" and "World Chats" or level))
end

-- In a fight the wheel shows the lists as they were when the fight started: WoW's secure side (the fight route)
-- knows only those (wheelSync.sync writes them into it out of a fight), and both must agree on what a slot holds.
-- wheelSync: frozen (lists per level), tookFocus, attr (what secRing holds), sync() and pick() (fight route, below)
local wheelSync = { frozen = {}, tookFocus = false, attr = {},
                    levels = { "top", "Whisper", "Friends", "Recent", "World", "Options", "Commands" } }
local function ringEntries(lv)
  if InCombatLockdown() and wheelSync.frozen[lv] then return wheelSync.frozen[lv] end
  return lv == "top" and topEntries() or subEntries(lv)
end

local function flash(msg) end                          -- (the status line sat on top of the card: removed)

local function openRing()
  note(string.format("ring: IsInGroup=%s members=%s party1=%s raid=%s guild=%s", tostring(IsInGroup and IsInGroup()),
       tostring(GetNumGroupMembers and GetNumGroupMembers()), tostring(UnitExists("party1")), tostring(IsInRaid()), tostring(IsInGuild())))
  layout()
  level, entries, highlight = "top", ringEntries("top"), nil
  if box:IsShown() and box:HasFocus() then             -- the wheel's keys must reach the bindings (fight route)
    box:ClearFocus(); wheelSync.tookFocus = true
  end
  flash("Now: " .. channelLabel(DB.channel))
  draw()
  ring:Show()
  if hintSway then hintSway:Play() end
end

local function closeRing()
  ring:Hide(); highlight = nil
  if wheelSync.tookFocus then
    wheelSync.tookFocus = false
    if box:IsShown() and not combatShown then box:SetFocus() end
  end
end

local function highlightSlot(i)
  if not ring:IsShown() or i > 8 then return end
  if i ~= highlight then highlight = i; draw() end
end

local highlightIndex
local function pick()                                  -- the tool picked the highlighted slot
  if not ring:IsShown() or not highlight then return end
  highlightIndex = highlight
  local e = entries[highlight]
  highlight = nil
  if not e then                                        -- empty slot: nothing changes, the default stays
    flash("|cffff8060nobody there|r  ·  still: " .. channelLabel(DB.channel))
    draw()
    return
  end
  note("pick " .. level .. ": " .. tostring(e[1]))
  if e[3] == "back" then
    level = level == "Commands" and "Options" or "top"
    entries = ringEntries(level)
    flash("")
    draw()
  elseif e[3] == "sub" then
    if e[2] == "Friends" then requestFriends() end
    level, entries = e[2], ringEntries(e[2])
    local empty = true
    for i = 1, 7 do if entries[i] then empty = false end end
    flash(empty and "|cffff8060(nobody yet)|r" or "")
    draw()
  elseif e[3] == "channel" then
    local ch = {}
    for k, v in pairs(e[2]) do ch[k] = v end
    ch.sector = level == "top" and highlightIndex or SECTOR[level]
    DB.channel = ch                                    -- the pick is the new default (disabled ones too:
    flash("Now: " .. channelLabel(ch))                  -- WoW then says why it can't send)
    if box:IsShown() and not combatShown then setBoxChannel(ch); fitBox() end   -- a waiting text goes there too
    if wheelSync.pick then wheelSync.pick(ch) end                 -- the fight route follows (WoW's secure side saw the pick too)
    if ind:IsShown() then indicatorDestination() end
    draw()
  elseif e[3] == "command" then
    local ok, err = pcall(e[2])
    if not ok then note("command failed: " .. tostring(err)) end
  elseif e[3] == "option" then
    local o = e[2]
    DB.mode = o[2]
    if o[3] then DB.countdown = o[3] end
    say("send: " .. o[1])
  end
end

------------------------------------------------------------------ WoW's own chat sets the default too
-- Whatever the player last sent (by voice or typed in WoW's chat) is "the selected destination".
local SECTOR_OF = { SAY = 1, YELL = 1, PARTY = 2, RAID = 2, RAID_WARNING = 2, BATTLEGROUND = 2, INSTANCE_CHAT = 2,
                    GUILD = 3, OFFICER = 3, WHISPER = 4, CHANNEL = 7 }
hooksecurefunc("SendChatMessage", function(_, chatType, _, target)
  if not DB or not chatType or not SECTOR_OF[chatType] then return end
  local ch = { type = chatType, sector = SECTOR_OF[chatType] }
  if chatType == "WHISPER" then
    ch.target = target and tostring(target)
    remember(DB.whispers, ch.target)
  elseif chatType == "CHANNEL" then
    ch.target = tonumber(target) or target
    local _, name = GetChannelName(ch.target)
    ch.label = name
  end
  DB.channel = ch
end)
if BNSendWhisper then
  hooksecurefunc("BNSendWhisper", function(id)
    if not DB or not id then return end
    local acc = C_BattleNet and C_BattleNet.GetAccountInfoByID and C_BattleNet.GetAccountInfoByID(id)
    local label = acc and ((acc.accountName ~= "" and acc.accountName) or acc.battleTag) or "Battle.net"
    DB.channel = { type = "BN_WHISPER", target = id, label = (label:gsub("#%d+$", "")), sector = 5 }
  end)
end

------------------------------------------------------------------ signals
-- F5/F6/F7 follow the typed text: the catcher hands it to the box first. The fight route has no correction menu
-- (its text lives in WoW's secure buttons, which our code can't change in a fight).
local function inFightRoute(what)
  if combatShown then note(what .. ": not in the fight route") end
  return combatShown
end
local CS = { F1 = openRing, F2 = closeRing, F3 = pick, F4 = openBox,
             F5 = function() adoptCatch("F5"); startCountdown() end,
             F6 = function() adoptCatch("F6"); if correctionOpen() then corr:Hide() end sendBox("tool") end,
             F7 = function() adoptCatch("F7"); if not inFightRoute("correction") then openCorrection() end end,
             -- A word said again, but no correction menu is open (the app can't know: its text went into another
             -- text field, 2026-12-11): the letters must still land somewhere, never in WoW as key presses.
             F8 = function()
               if inFightRoute("word again") then return end
               replaceBegin()
               if not correctionOpen() then note("word again without the menu: a new text"); openBox() end
             end,
             F9 = function()
               if combatShown then return end
               if correctionOpen() then replaceDone()
               elseif adoptCatch("F9") and box:IsShown() then setTip("|cff5ee05eReady|r", KEYS) end
             end,
             F10 = function() indicate("listen") end, F11 = function() indicate("work") end,
             F12 = function() indicate(nil) end }
local SH = {}
for i = 1, 8 do SH["F" .. i] = function() highlightSlot(i) end end
-- Shift+F9 is still accepted from older apps that send a startup signal.
local helloSeen = false
SH.F9 = function()
  if helloSeen then return end
  helloSeen = true
  if not ind:IsShown() then
    indicate("ready")
    C_Timer.After(4, function() if indWhat == "ready" then indicate(nil) end end)
  end
end

local function onSignal(map, key, via)
  local h = map[key]
  if not h then return end
  note((map == CS and "C-S-" or "S-") .. key .. " via " .. via)
  local ok, err = pcall(h)
  if not ok then note("HANDLER ERROR " .. key .. ": " .. tostring(err)) end
end

-- our box has focus: the keys arrive here
local function focusedSignal(_, key)
  if IsShiftKeyDown() and IsControlKeyDown() then onSignal(CS, key, "box")
  elseif IsShiftKeyDown() then onSignal(SH, key, "box") end
end
box:SetScript("OnKeyDown", focusedSignal)
catcher:SetScript("OnKeyDown", focusedSignal)         -- F5/F6/F7 arrive here while the catcher has the focus

------------------------------------------------------------------ the fight route (2026-12-07)
-- In a fight WoW 12 blocks SendChatMessage from addon code, but MACROS may still chat (Blizzard, 2026-03: during a
-- boss encounter only group chat and whispers to people in the instance). So in a fight a dictation becomes a
-- macro line that WoW runs as its own code, the way GamepadSuite's chat keyboard sends (it works on this client):
--   Ctrl+Shift+F4 clicks secBegin. Its restricted (secure) code, in a fight, binds the keys the tool types (a-z,
--   A-Z, digits, punctuation, space) to secKey; each letter appends to secKey's text and writes "<slash> text"
--   into secSend's macro. A, or the tool's Ctrl+Shift+F6, clicks secSend: WoW runs the line (/p, /ra, /i, /g,
--   /s, /w Name, /N). B or Esc drops it. Then the keys are WoW's own again.
-- Our ordinary code only SHOWS the text in the box (read-only, no focus, the pad buttons go to those bindings).
-- The wheel's keys (Shift+F1-8 highlight, Ctrl+Shift+F1/F2/F3 open/close/pick) click secRing, whose secure code
-- follows the wheel and moves the route's destination on a pick, in a fight too (2026-12-07: answering a friend in
-- a fight went to Party, the destination from before the fight). wheelSync.sync copies the wheel's lists into it out of
-- a fight; in a fight the wheel shows those same lists (frozen).
-- Limits: no correction menu / Y edit; Battle.net whispers have no chat command (held until the fight ends).
-- /deckme fighttest = use this route out of a fight too (to try it without fighting).
local SLASH = { SAY = "/s ", YELL = "/y ", PARTY = "/p ", RAID = "/ra ", RAID_WARNING = "/rw ", INSTANCE_CHAT = "/i ",
                BATTLEGROUND = "/i ", GUILD = "/g ", OFFICER = "/o " }
local function slashFor(ch)
  if not ch then return nil end
  if SLASH[ch.type] then return SLASH[ch.type] end
  if ch.type == "WHISPER" and ch.target and ch.target ~= "" then return "/w " .. ch.target .. " " end
  if ch.type == "CHANNEL" and tonumber(ch.target) then return "/" .. ch.target .. " " end
  return nil                                           -- Battle.net whisper, "(nobody)"
end

-- the keys the tool types (service/vkeyboard.py, US layout): WoW key name -> character ("|" is left out: it is
-- WoW's escape character in chat lines)
local TYPED = { { "SPACE", " " }, { "SHIFT-SPACE", " " } }
for c in ("abcdefghijklmnopqrstuvwxyz"):gmatch(".") do
  table.insert(TYPED, { c:upper(), c })
  table.insert(TYPED, { "SHIFT-" .. c:upper(), c:upper() })
end
do
  local plain, shifted = "1234567890-=[];',./`", "!@#$%^&*()_+{}:\"<>?~"
  for i = 1, #plain do
    table.insert(TYPED, { plain:sub(i, i), plain:sub(i, i) })
    table.insert(TYPED, { "SHIFT-" .. plain:sub(i, i), shifted:sub(i, i) })
  end
end

local secBegin, secKey, secSend, secRing             -- made out of a fight (see makeSecure)
local resetFightRoute                                  -- (defined after bindKeys)
local secChannel                                       -- the destination the secure buttons hold now

local function syncFightRoute()                        -- out of a fight: the current destination into secKey
  if not secKey or InCombatLockdown() then return end
  local ch = DB and DB.channel
  local slash = slashFor(ch)
  local ok = secKey:GetAttribute("prefix") == slash or pcall(secKey.SetAttribute, secKey, "prefix", slash)
  if ok then secChannel = slash and ch or nil end
  -- the correction menu is open: Ctrl+Shift+F8 (word again) belongs to it, not to the fight route
  if secBegin then secBegin:SetAttribute("menu", correctionOpen() and 1 or nil) end
end

-- Did WoW really send it? Our own line comes back as a chat event (whispers as *_INFORM). LOG ONLY: the check
-- cried wolf in game (2026-12-07: "didn't show your message" for lines people did get), so it says nothing on screen.
local echoWait
local function expectEcho(text, where)
  local id = {}
  echoWait = { text = text, id = id }
  C_Timer.After(3, function()
    if echoWait and echoWait.id == id then
      local unreadable = echoWait.unreadable
      echoWait = nil
      note("fight route: no echo within 3 s to " .. where .. (unreadable and " (chat was unreadable)" or ""))
    end
  end)
end
local function seeEcho(event, msg, sender)
  if not echoWait then return end
  local ok, same = pcall(function()                    -- (chat text can be a "secret" value in WoW 12 fights)
    return strtrim(msg) == echoWait.text
           and (event:find("INFORM") or short(sender) == UnitName("player"))
  end)
  if not ok then echoWait.unreadable = true
  elseif same then note("fight route: WoW confirmed the message (" .. event .. ")"); echoWait = nil
  elseif not echoWait.logged then
    echoWait.logged = true
    pcall(function() note("fight route: other chat line " .. event .. " from " .. tostring(sender)) end)
  end
end

-- the wheel's lists into secRing (out of a fight; not while the wheel is open): per level and slot "kind-L-N" =
-- back / sub / dest / other, "sub-L-N" = the level it opens, "dest-L-N" = its chat command ("" = none)
function wheelSync.sync()
  if not secRing or not DB or InCombatLockdown() or ring:IsShown() then return end
  local snap = {}
  for _, lv in ipairs(wheelSync.levels) do
    local e = lv == "top" and topEntries() or subEntries(lv)
    snap[lv] = e
    for i = 1, 8 do
      local x, v = e[i], { kind = false, sub = false, dest = false }
      if x then
        if x[3] == "back" then v.kind = "back"
        elseif x[3] == "sub" then v.kind, v.sub = "sub", x[2]
        elseif x[3] == "channel" then v.kind, v.dest = "dest", slashFor(x[2]) or ""
        else v.kind = "other" end
      end
      for name, value in pairs(v) do
        local a = name .. "-" .. lv .. "-" .. i
        if wheelSync.attr[a] ~= value then secRing:SetAttribute(a, value or nil); wheelSync.attr[a] = value end
      end
    end
  end
  wheelSync.frozen = snap
end

-- after a wheel pick (pick() above). Out of a fight the route simply takes the new destination; in a fight
-- secRing's secure code has already moved it, if it saw the pick (the wheel's keys reach it as bindings).
function wheelSync.pick(ch)
  if not secKey then return end
  if not InCombatLockdown() then syncFightRoute(); return end
  local p = secKey:GetAttribute("prefix")
  if p == slashFor(ch) then
    secChannel = p and ch or nil
    note("fight route now to " .. (p and channelLabel(ch) or "(no chat command: held until the fight ends)"))
  else
    note("fight route: the secure side missed this pick, still " .. channelLabel(secChannel))
  end
  if combatShown then
    setBoxChannel(secChannel or ch); fitBox()
    if not secChannel then setTip("|cffffd100Sent when the fight ends|r", KEYS_FIGHT) end
  end
end

local function showFightText(text)                    -- read-only box for the fight route
  if box:IsShown() and not combatShown then            -- a text from before the fight still waits: keep it
    local waiting = strtrim((box:GetText() or ""):gsub("\n", " "))
    if waiting ~= "" and boxChannel then holdForFight(waiting, boxChannel) end
  end
  if not box:IsShown() then
    placeBox()
    setBoxChannel(secChannel or DB.channel)
    box:SetText("")
    box:Show()
    setTip("|cffffd100In a fight|r", KEYS_FIGHT)
  end
  combatShown = true
  box:ClearFocus()                                     -- typed keys must reach the secure bindings, not the box
  box:EnableGamePadButton(false)                       -- A / B must reach them too
  box:SetText(text or "")
  if ind then ind:Hide() end
end

local function makeSecure()
  if secBegin or InCombatLockdown() then return end
  local bindLines, clearLines = {}, {}
  for i, k in ipairs(TYPED) do
    table.insert(bindLines, ('self:SetBinding(true, %q, "CLICK WowVoiceSecKey:k%d")'):format(k[1], i))
    table.insert(clearLines, ('self:SetBinding(true, %q, nil)'):format(k[1]))
  end
  secSend = CreateFrame("Button", "WowVoiceSecSend", UIParent, "SecureActionButtonTemplate")
  secSend:RegisterForClicks("AnyDown")                 -- as GamepadSuite's chat sender (Core/AdapterKeyboard.lua)
  secSend:SetAttribute("useOnKeyDown", true)
  secSend:SetAttribute("type", "macro")
  secSend:SetAttribute("macrotext", "")

  secKey = CreateFrame("Button", "WowVoiceSecKey", UIParent, "SecureHandlerClickTemplate")
  secKey:RegisterForClicks("AnyDown")
  for i, k in ipairs(TYPED) do if k[2] ~= "|" then secKey:SetAttribute("ch-k" .. i, k[2]) end end
  SecureHandlerSetFrameRef(secKey, "send", secSend)
  secKey:SetAttribute("_onclick", [[
    local c = self:GetAttribute("ch-" .. button)
    if not c then return end
    local p = self:GetAttribute("prefix") or ""
    local t = (self:GetAttribute("text") or "") .. c
    if #p + #t > 255 then return end
    self:SetAttribute("text", t)
    self:GetFrameRef("send"):SetAttribute("macrotext", p .. t)
  ]])

  -- the wheel, mirrored: clicks "open"/"close"/"pick"/"1".."8" (the tool's ring keys, bound in bindKeys)
  secRing = CreateFrame("Button", "WowVoiceSecRing", UIParent, "SecureHandlerClickTemplate")
  secRing:RegisterForClicks("AnyDown")
  SecureHandlerSetFrameRef(secRing, "key", secKey)
  SecureHandlerSetFrameRef(secRing, "send", secSend)
  secRing:SetAttribute("_onclick", [[
    if button == "open" or button == "close" then
      self:SetAttribute("level", "top")
      self:SetAttribute("hl", nil)
      return
    end
    local n = tonumber(button)
    if n then self:SetAttribute("hl", n) return end
    if button ~= "pick" then return end
    local level, hl = self:GetAttribute("level") or "top", self:GetAttribute("hl")
    self:SetAttribute("hl", nil)
    if not hl then return end
    local kind = self:GetAttribute("kind-" .. level .. "-" .. hl)
    if kind == "back" then
      self:SetAttribute("level", level == "Commands" and "Options" or "top")
    elseif kind == "sub" then
      self:SetAttribute("level", self:GetAttribute("sub-" .. level .. "-" .. hl) or "top")
    elseif kind == "dest" then
      local p = self:GetAttribute("dest-" .. level .. "-" .. hl)
      if p == "" then p = nil end
      local k = self:GetFrameRef("key")
      k:SetAttribute("prefix", p)
      local t = k:GetAttribute("text") or ""
      if t ~= "" then self:GetFrameRef("send"):SetAttribute("macrotext", p and (p .. t) or "") end
      self:SetAttribute("level", "top")
    elseif kind then
      self:SetAttribute("level", "top")                   -- an option or command: the wheel closes
    end
  ]])

  secBegin = CreateFrame("Button", "WowVoiceSecBegin", UIParent, "SecureHandlerClickTemplate")
  secBegin:RegisterForClicks("AnyDown")
  SecureHandlerSetFrameRef(secBegin, "key", secKey)
  SecureHandlerSetFrameRef(secBegin, "send", secSend)
  secBegin:SetAttribute("finish", table.concat(clearLines, "\n") .. [[
    self:SetBinding(true, "PAD1", nil)
    self:SetBinding(true, "PAD2", nil)
    self:SetBinding(true, "ESCAPE", nil)
    self:SetBinding(true, "CTRL-SHIFT-F6", "CLICK WowVoiceCTRLSHIFTF6:LeftButton")
    self:SetAttribute("capturing", nil)
    self:GetFrameRef("key"):SetAttribute("text", "")
    self:GetFrameRef("send"):SetAttribute("macrotext", "")
  ]])
  secBegin:SetAttribute("_onclick", [[
    if button == "drop" then
      if self:GetAttribute("capturing") then self:RunAttribute("finish") end
      return
    end
    if button == "word" and self:GetAttribute("menu") then return end   -- the word goes to the correction menu
    if self:GetAttribute("capturing") then return end      -- letters are coming in already: the tool adds to them
    if not (PlayerInCombat() or self:GetAttribute("force")) then return end
    local k = self:GetFrameRef("key")
    if not k:GetAttribute("prefix") then return end         -- no chat command for this destination
    k:SetAttribute("text", "")
    self:GetFrameRef("send"):SetAttribute("macrotext", "")
    self:SetAttribute("capturing", 1)
    self:SetBinding(true, "CTRL-SHIFT-F6", "CLICK WowVoiceSecSend:LeftButton")
    self:SetBinding(true, "PAD1", "CLICK WowVoiceSecSend:LeftButton")
    self:SetBinding(true, "PAD2", "CLICK WowVoiceSecBegin:drop")
    self:SetBinding(true, "ESCAPE", "CLICK WowVoiceSecBegin:drop")
  ]] .. table.concat(bindLines, "\n"))
  -- A with no text: just end. After the macro ran: give the keys back. (WoW runs the after-part ONLY when the
  -- before-part returns a message: without it the route stayed open and every new dictation was added to the
  -- previous text until B, 2026-12-07.)
  SecureHandlerWrapScript(secSend, "OnClick", secBegin, [[
    if (control:GetFrameRef("key"):GetAttribute("text") or "") == "" then
      control:RunAttribute("finish")
      return false
    end
    return nil, "sent"
  ]], [[ control:RunAttribute("finish") ]])

  -- what our ordinary code does around those clicks (only showing and logging)
  secBegin:HookScript("OnClick", function(self, button)
    if button == "drop" then
      if combatShown then closeBox("B (fight route)") end
    elseif self:GetAttribute("capturing") then
      note((button == "word" and "C-S-F8" or "C-S-F4") .. " via binding: fight route to " .. channelLabel(secChannel))
      showFightText(secKey:GetAttribute("text"))
    else
      onSignal(CS, button == "word" and "F8" or "F4", "binding")
    end
  end)
  local fightText = ""
  secKey:HookScript("OnClick", function(self)
    fightText = self:GetAttribute("text") or ""
    if combatShown then box:SetText(fightText) end
  end)
  secSend:HookScript("PostClick", function()
    C_Timer.After(0, function() resetFightRoute("still open after a send") end)   -- safety net (out of a fight)
    if not combatShown then return end
    local text = strtrim(fightText)
    fightText = ""
    if text ~= "" and not secChannel then              -- picked a Battle.net friend mid-way: no chat command
      note("fight route: no chat command for " .. channelLabel(DB.channel) .. ", held")
      holdForFight(text, DB.channel)
    elseif text ~= "" then
      note("fight route: WoW ran the line to " .. channelLabel(secChannel) .. " (" .. #text .. " letters)")
      expectEcho(text, channelLabel(secChannel))
    else
      note("fight route: A with no text, ended")
    end
    closeBox()
  end)
  local RING_SIGNAL = { open = { CS, "F1" }, close = { CS, "F2" }, pick = { CS, "F3" } }
  for i = 1, 8 do RING_SIGNAL[tostring(i)] = { SH, "F" .. i } end
  secRing:HookScript("OnClick", function(_, button)    -- after its secure code: our ordinary wheel
    local sig = RING_SIGNAL[button]
    if sig then onSignal(sig[1], sig[2], "binding") end
  end)
  local function syncSecure()                          -- (a failing wheel copy must not stop the bindings)
    syncFightRoute()
    local ok, err = pcall(wheelSync.sync)
    if not ok and not wheelSync.failed then wheelSync.failed = true; note("wheel copy failed: " .. tostring(err)) end
  end
  syncSecure()
  C_Timer.NewTicker(1, syncSecure)                      -- keeps destination + wheel current until a fight starts
  note("fight route ready (" .. #TYPED .. " keys)")
end

-- nothing has focus: override bindings to hidden buttons (a key binding click is a hardware event). The owner of
-- the bindings is secBegin, so its secure code can swap keys in a fight (Ctrl+Shift+F4 itself clicks secBegin).
local owner = CreateFrame("Frame")
local function bindKeys()
  makeSecure()
  local bindOwner = secBegin or owner                  -- (a /reload in a fight: the plain owner until it ends)
  if secBegin then ClearOverrideBindings(owner) end
  for map, prefix in pairs({ [CS] = "CTRL-SHIFT-", [SH] = "SHIFT-" }) do
    for key in pairs(map) do
      local name = "WowVoice" .. prefix:gsub("%-", "") .. key
      local b = _G[name] or CreateFrame("Button", name, UIParent)
      b:SetScript("OnClick", function() onSignal(map, key, "binding") end)
      local ringButton = secRing and (map == CS and ({ F1 = "open", F2 = "close", F3 = "pick" })[key]
                                      or map == SH and tonumber(key:sub(2)) and tonumber(key:sub(2)) <= 8 and key:sub(2))
      if map == CS and key == "F4" and secBegin then
        SetOverrideBindingClick(bindOwner, true, prefix .. key, "WowVoiceSecBegin")
      elseif map == CS and key == "F8" and secBegin then
        SetOverrideBindingClick(bindOwner, true, prefix .. key, "WowVoiceSecBegin", "word")
      elseif ringButton then
        SetOverrideBindingClick(bindOwner, true, prefix .. key, "WowVoiceSecRing", ringButton)
      else
        SetOverrideBindingClick(bindOwner, true, prefix .. key, name)
      end
    end
  end
end

-- Out of a fight our ordinary code may put the keys back itself, if the secure route is somehow still open.
resetFightRoute = function(why)
  if not secBegin or InCombatLockdown() or not secBegin:GetAttribute("capturing") then return end
  ClearOverrideBindings(secBegin)
  secBegin:SetAttribute("capturing", nil)
  secKey:SetAttribute("text", "")
  secSend:SetAttribute("macrotext", "")
  bindKeys()
  if combatShown then closeBox() end
  note("fight route reset: " .. why)
end

------------------------------------------------------------------ voice context
-- The tool can't ask WoW anything (sandbox), but it reads this addon's saved file, which WoW writes on /reload
-- and logout. So at logout/reload the addon saves what is relevant right now: quest titles + objectives (items,
-- creatures), zone, bag items, items of the last vendors, online guild members, friends, group. The tool adds
-- them to its names list. When the quest log or a vendor brings new words, the context is "outdated": a small
-- pill under the listening card says so; Options › Refresh context (= /reload) saves a fresh one.
-- The quest log is read WHILE PLAYING (on every change) and kept in DB.questTerms: at logout/reload it may already
-- be empty (v0.4.19 saved no quests at all). Old API (GetQuestLogTitle) or new (C_QuestLog.GetInfo), whichever exists.
local function questList()
  local list = {}                                      -- { {title=, header=, objectives={...}} }
  local Q = C_QuestLog
  local n = (GetNumQuestLogEntries and GetNumQuestLogEntries())
         or (Q and Q.GetNumQuestLogEntries and Q.GetNumQuestLogEntries()) or 0
  for i = 1, n do
    local title, isHeader, questID
    if GetQuestLogTitle then
      local _
      title, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
    elseif Q and Q.GetInfo then
      local info = Q.GetInfo(i)
      if info then title, isHeader, questID = info.title, info.isHeader, info.questID end
    end
    if title then
      local q = { title = title, header = isHeader, objectives = {} }
      if not isHeader then
        if GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
          for j = 1, (GetNumQuestLeaderBoards(i) or 0) do
            local text = GetQuestLogLeaderBoard(j, i)
            if text then table.insert(q.objectives, text) end
          end
        end
        if #q.objectives == 0 and questID and Q and Q.GetQuestObjectives then
          for _, o in ipairs(Q.GetQuestObjectives(questID) or {}) do
            if o.text then table.insert(q.objectives, o.text) end
          end
        end
      end
      table.insert(list, q)
    end
  end
  return list
end

local function questTermsNow()
  local out = {}
  for _, q in ipairs(questList()) do
    table.insert(out, q.title)
    for _, text in ipairs(q.objectives) do
      table.insert(out, (text:gsub(":%s*%d+%s*/%s*%d+%s*$", ""):gsub("^%d+%s*/%s*%d+%s+", ""):gsub("%s+slain$", "")))
    end
  end
  return out
end

local function snapshotQuests()
  local ok, terms = pcall(questTermsNow)
  if not ok then note("quest read failed: " .. tostring(terms)) return end
  if #terms == 0 then return end                       -- logging out / not loaded yet: keep the last copy
  local joined = table.concat(terms, ";")
  if joined ~= DB.questTermsJoined then
    DB.questTerms, DB.questTermsJoined = terms, joined
    note("quests read: " .. #terms .. " terms (" .. (GetQuestLogTitle and "old" or "C_QuestLog") .. " API)")
  end
  local zone, sub = GetRealZoneText and GetRealZoneText(), GetSubZoneText and GetSubZoneText()
  if zone and zone ~= "" then DB.zoneTerms = { zone, sub } end
end

local function ctxTerms()
  local seen, out = {}, {}
  local function add(t)
    if type(t) ~= "string" then return end
    t = strtrim((t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub(";", " ")))
    if #t >= 3 and #t <= 40 and not seen[t:lower()] then seen[t:lower()] = true; table.insert(out, t) end
  end
  snapshotQuests()
  for _, t in ipairs(DB.questTerms or {}) do add(t) end
  for _, t in ipairs(DB.zoneTerms or {}) do add(t) end
  add(GetRealZoneText()); add(GetSubZoneText())
  local C = C_Container
  local numSlots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
  local itemLink = (C and C.GetContainerItemLink) or GetContainerItemLink
  for bag = 0, 4 do
    for slot = 1, (numSlots and numSlots(bag) or 0) do
      local link = itemLink(bag, slot)
      if link then add(link:match("%[(.-)%]")) end
    end
  end
  for _, name in ipairs(DB.vendorItems or {}) do add(name) end
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
    local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
    if name and online then add(short(name)) end
  end
  for _, item in ipairs(friendsList()) do if not item[3] then add(item[1]) end end
  local unit = IsInRaid() and "raid" or "party"
  for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do add(UnitName(unit .. i)) end
  return out
end

local function questSig()
  local t = {}
  local ok, list = pcall(questList)
  for _, q in ipairs(ok and list or {}) do if not q.header then table.insert(t, q.title) end end
  table.sort(t)
  return table.concat(t, ";")
end

local ctxSaved, ctxQuestSig = nil, nil                  -- what the tool has (from the last save)
local ctxPill = CreateFrame("Frame", nil, ind, BackdropTemplateMixin and "BackdropTemplate" or nil)
ctxPill:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16,
                      edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
ctxPill:SetBackdropColor(0.05, 0.04, 0.03, 0.92)
ctxPill:SetBackdropBorderColor(1, 0.55, 0.15, 1)
ctxPill:SetPoint("TOP", ind, "BOTTOM", 0, -4)
local ctxText = ctxPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
ctxText:SetPoint("CENTER")
ctxText:SetText("|cffffa040Voice context outdated|r  ·  Options › Refresh context |cffb0a890(reloads your UI)|r")
ctxPill:SetSize(ctxText:GetStringWidth() + 20, ctxText:GetStringHeight() + 12)
ctxPill:Hide()

local function setOutdated(why)
  if ctxState.outdated then return end
  ctxState.outdated = true
  ctxPill:Show()
  note("context outdated: " .. why)
end

local function saveContext()
  local ok, terms = pcall(ctxTerms)
  if ok then
    DB.ctx = table.concat(terms, ";")
    DB.ctxAt = time()
  else
    note("context failed: " .. tostring(terms))
  end
end

local function merchantItemName(i)                     -- WoW 1.60.1.71139 removed GetMerchantItemInfo
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local info = C_MerchantFrame.GetItemInfo(i)
    return info and info.name
  elseif GetMerchantItemInfo then
    return (GetMerchantItemInfo(i))
  end
end

local function seeVendor()
  local names = {}
  for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local ok, name = pcall(merchantItemName, i)
    if ok and name then table.insert(names, name) end
  end
  if #names == 0 then return end
  DB.vendorItems = DB.vendorItems or {}
  local have = {}
  for _, n in ipairs(DB.vendorItems) do have[n] = true end
  local new = 0
  for i = #names, 1, -1 do
    if not have[names[i]] then table.insert(DB.vendorItems, 1, names[i]); new = new + 1 end
  end
  if new > 0 then note("vendor seen: " .. new .. " new items") end
  while #DB.vendorItems > 150 do table.remove(DB.vendorItems) end
  if new > 0 and ctxSaved then
    for _, n in ipairs(names) do if not ctxSaved[n:lower()] then setOutdated("vendor " .. n) break end end
  end
end

------------------------------------------------------------------ updates (done by the app, while WoW is closed)
-- The app installs new releases by itself when Battle.net or WoW starts, before WoW loads this addon. Here only a
-- chat line on the first start of a new version (Release.lua: what this version is and what is left to do).
-- No popups: WoW's StaticPopups and secure buttons from an addon got "blocked by Blizzard UI" on this client.
local function afterUpdate()
  local R = WowVoiceRelease
  if not (R and R.version == VERSION) or DB.seenRelease == VERSION then return end
  local first = DB.seenRelease == nil                   -- a fresh install: nothing to report
  DB.seenRelease = VERSION
  if first then return end
  local todo = R.after == "restart_wow" and " |cffffd100Quit WoW completely and start it again to finish.|r"
            or R.after == "restart_steam" and " |cffffd100Restart Steam to finish (Desktop Mode: Steam menu > Exit;"
                                               .. " Game Mode: restart the Deck).|r"
            or ""
  say("updated to v" .. VERSION .. (R.notes and R.notes ~= "" and (": " .. R.notes) or "") .. "." .. todo)
end

local function sayMisfit()                              -- the app noted it in our save file (updater.note_misfit)
  if DB.misfit == "app_older" then
    say("|cffff8060the app is older than this addon.|r Exit WoW entirely, it updates itself.")
  elseif DB.misfit == "addon_older" then
    say("|cffff8060this addon is older than the app.|r Update it in CurseForge.")
  end
  DB.misfit = nil
end

------------------------------------------------------------------ first start: "reload once"
-- On the very first start the app knows nothing of this game. The friends list, the guild roster and the quest log
-- arrive from the server a few seconds after login; the hint waits for them (a reload before would save a thin list).
local firstHint = { friends = false, guild = false, quests = false }
local hintEvents = CreateFrame("Frame")
for _, ev in ipairs({ "FRIENDLIST_UPDATE", "GUILD_ROSTER_UPDATE", "QUEST_LOG_UPDATE" }) do hintEvents:RegisterEvent(ev) end
hintEvents:SetScript("OnEvent", function(_, event)
  if event == "FRIENDLIST_UPDATE" then firstHint.friends = true
  elseif event == "GUILD_ROSTER_UPDATE" then firstHint.guild = true
  else firstHint.quests = true end
  firstHint.show(false)
end)
function firstHint.show(force)
  if not firstHint.armed or firstHint.done or (DB and DB.ctx) then return end
  if not force and not (firstHint.friends and (firstHint.guild or not IsInGuild()) and firstHint.quests) then return end
  firstHint.done = true
  C_Timer.After(2, function()                          -- let the last updates settle
    say("just learned about your game: your quests, friends, guild and bags. Reload once so voice typing "
        .. "knows those names: double-press and hold R4, then Options > Refresh context.")
  end)
end

------------------------------------------------------------------ events
local nextActionLog = {}
owner:RegisterEvent("ADDON_LOADED")
owner:RegisterEvent("PLAYER_LOGOUT")
owner:RegisterEvent("QUEST_LOG_UPDATE")
owner:RegisterEvent("MERCHANT_SHOW")
owner:RegisterEvent("MERCHANT_UPDATE")
owner:RegisterEvent("PLAYER_LOGIN")
owner:RegisterEvent("ADDON_ACTION_BLOCKED")
owner:RegisterEvent("ADDON_ACTION_FORBIDDEN")
pcall(owner.RegisterEvent, owner, "MACRO_ACTION_BLOCKED")        -- (the fight route sends as a macro)
pcall(owner.RegisterEvent, owner, "MACRO_ACTION_FORBIDDEN")
if DisplayInterfaceActionBlockedMessage then           -- WoW's "Interface action failed because of an AddOn"
  hooksecurefunc("DisplayInterfaceActionBlockedMessage", function() note("WoW showed: interface action failed") end)
end
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
for _, ev in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_SAY", "CHAT_MSG_YELL",
                      "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
                      "CHAT_MSG_GUILD", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "FRIENDLIST_UPDATE", "GUILD_ROSTER_UPDATE" }) do
  owner:RegisterEvent(ev)
end
for _, ev in ipairs({ "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_BATTLEGROUND",
                      "CHAT_MSG_BATTLEGROUND_LEADER", "CHAT_MSG_CHANNEL", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_OFFICER" }) do
  pcall(owner.RegisterEvent, owner, ev)            -- battleground chat fills Recent too (names differ per client)
end
owner:SetScript("OnEvent", function(self, event, a1, a2, ...)
  if event:find("^CHAT_MSG_") then seeEcho(event, a1, a2) end      -- the fight route's own line coming back
  if event:find("_ACTION_BLOCKED$") or event:find("_ACTION_FORBIDDEN$") then
    if sending then sendBlocked = true end             -- our own SendChatMessage: sendNow() reports it
    if not DB then return end
    local action = event .. ": " .. tostring(a1) .. " " .. tostring(a2)
                   .. (InCombatLockdown() and " (in a fight)" or "") .. (sending and " (our own send)" or "")
    local now = GetTime()
    -- A blocked gamepad action can repeat as the popup changes focus. Keep the earlier log entries.
    if now < (nextActionLog[action] or 0) then return end
    nextActionLog[action] = now + 5
    local stack = debugstack(2, 16, 8)
    note(action .. (stack and stack ~= "" and " | " .. stack:gsub("\n", " / ") or ""))
  elseif event == "ADDON_LOADED" and a1 == "MySteamDeckGetsMe" then
    WowVoiceDB = WowVoiceDB or {}
    for k, v in pairs(DEFAULTS) do if WowVoiceDB[k] == nil then WowVoiceDB[k] = v end end
    if WowVoiceDB.cameraSaved then                     -- left by v0.2.3
      for name, value in pairs(WowVoiceDB.cameraSaved) do pcall(SetCVar, name, value) end
      WowVoiceDB.cameraSaved = nil
    end
    DB = WowVoiceDB
    DB.updateRequest, DB.updateSnooze = nil, nil       -- (left by v0.5.0-0.5.11's update button)
    DB.log = {}
    note("loaded v" .. VERSION)
    DB.unitMenu = nil
    ctxSaved = {}
    for t in (DB.ctx or ""):gmatch("[^;]+") do ctxSaved[t:lower()] = true end
  elseif event == "PLAYER_LOGIN" then
    C_Timer.After(8, function() afterUpdate(); sayMisfit() end)
    bindKeys()
    requestFriends()
    layout()
    if IsInGuild() then
      if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
    end
    say("v" .. VERSION .. " ready · double-press & hold R4 = ring · /wowvoice")
    if not DB.ctx then                                 -- first start: the app knows nothing of this game yet
      setOutdated("never saved")
      firstHint.armed = true                           -- shown once friends, guild and quests have loaded
      C_Timer.After(20, function() firstHint.show(true) end)   -- at the latest
    end
  elseif not DB then
    return
  elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
    remember(DB.whispers, a2)
    if event == "CHAT_MSG_WHISPER" and a2 and a2 ~= "" then
      DB.whisperFrom = short(a2)
      note("whisper from " .. tostring(a2))
    end
  elseif event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then   -- in or out, like WoW
    local id = select(11, ...)                         -- arg13 = the friend's Battle.net account ID
    local acc = id and C_BattleNet and C_BattleNet.GetAccountInfoByID and C_BattleNet.GetAccountInfoByID(id)
    if acc and acc.battleTag then remember(DB.whispers, "bn:" .. acc.battleTag) end
    if event == "CHAT_MSG_BN_WHISPER" and acc and acc.battleTag then DB.whisperFrom = "bn:" .. acc.battleTag end
    if event == "CHAT_MSG_BN_WHISPER" then note("Battle.net whisper from id " .. tostring(id) .. (acc and acc.battleTag and "" or " (friend not found)")) end
  elseif event == "PLAYER_REGEN_DISABLED" then         -- a fight starts (still allowed to change secure buttons)
    syncFightRoute()
    pcall(wheelSync.sync)
    if catching then note("fight started while catching letters") end
  elseif event == "PLAYER_REGEN_ENABLED" then          -- the fight is over
    if not secBegin then bindKeys() end                -- (a /reload in a fight made no secure buttons)
    if not combatShown then resetFightRoute("fight over, nothing waiting") end
    sendHeld()
  elseif event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_RAID_WARNING" or event == "CHAT_MSG_OFFICER" then
    return                                             -- (only for the echo: channel talkers aren't "recent people")
  elseif event:find("^CHAT_MSG_") then
    remember(DB.recent, a2)
  elseif event == "GROUP_ROSTER_UPDATE" then
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local unit = IsInRaid() and "raid" or "party"
    for i = 1, n do remember(DB.recent, UnitName(unit .. i)) end
  elseif event == "GUILD_ROSTER_UPDATE" then
    wipe(guildNames)
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
      local n = GetGuildRosterInfo(i)
      if n then table.insert(guildNames, short(n)) end
    end
  elseif event == "FRIENDLIST_UPDATE" then
    if ring:IsShown() and level == "Friends" then entries = subEntries("Friends"); draw() end
  elseif event == "PLAYER_TARGET_CHANGED" then
    if targetName() then remember(DB.recent, targetName()) end
  elseif event == "PLAYER_LOGOUT" then                 -- also on /reload: WoW writes the file right after
    saveContext()
  elseif event == "QUEST_LOG_UPDATE" then
    snapshotQuests()
    local sig = questSig()
    if ctxQuestSig == nil then ctxQuestSig = sig        -- the quest log as it was saved
    elseif sig ~= ctxQuestSig then setOutdated("quest log changed") end
  elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
    seeVendor()
  end
end)

SLASH_WOWVOICE1 = "/deckme"
SLASH_WOWVOICE2 = "/wowvoice"                          -- the old name keeps working
SlashCmdList.WOWVOICE = function(msg)
  if msg == "ring" then openRing() return end
  local where = msg:match("^pos%s+(%a+)")
  if where == "left" or where == "center" or where == "right" then
    DB.pos = where; say("wheel position: " .. where); if ring:IsShown() then layout() end return
  end
  local n = tonumber(msg:match("^size%s+(%d+)"))
  if n then DB.wheelSize = n; say("wheel size " .. n); if ring:IsShown() then layout(); draw() end return end
  if msg == "close" then closeRing(); closeBox() return end
  if msg == "fighttest" then                           -- the fight route out of a fight, to try it safely
    if InCombatLockdown() or not secBegin then say("not now (in a fight, or not ready)") return end
    local on = not secBegin:GetAttribute("force")
    secBegin:SetAttribute("force", on or nil)
    syncFightRoute()
    say("fight route test " .. (on and ("|cff5ee05eON|r: dictations now go out as a macro line to " .. channelLabel(secChannel)
        .. " (A sends, B drops, no Edit). /deckme fighttest again to turn it off.") or "off"))
    note("fight route test " .. (on and "on" or "off"))
    return
  end
  say("v" .. VERSION .. " · last channel: " .. channelLabel(DB.channel) .. " · mode " .. DB.mode ..
      (DB.mode == "countdown" and (" " .. DB.countdown .. " s") or "") .. ".  /wowvoice ring · close · size N · pos left|center|right")
end
