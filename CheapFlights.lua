-- CheapFlights: on WoW Forever a direct multi-hop flight can cost far more than flying to a stop on the way and
-- taking a second flight from there (Redridge -> Menethil ~15s, via Ironforge about half). Zygor and RestedXP always
-- take the direct flight. This addon:
--   1. records the price list of every flight master you open, per character because reputation discounts change
--      prices (CheapFlightsCharDB.costs[from][to], copper);
--   2. wraps TakeTaxiNode: when a guide picks a destination and a known stop makes it cheaper, it flies to the stop;
--   3. at the stop, opening the flight master continues to the original destination (the guide's fly step is
--      already marked done by then, so the guide won't do it).
-- Prices from a stop are only known once you've opened that flight master since installing the addon.

local ADDON = ...

local DEFAULTS = {
  enabled = true,
  mode = "all",      -- "all": guide flights and your own clicks; "guides": only flights a guide addon takes
  minPct = 20,       -- redirect only when it saves at least this many percent...
  minCopper = 50,    -- ...and at least this much copper
  announce = true,   -- list the cheaper split routes in chat when a flight map opens
}

local DB             -- CheapFlightsDB: settings, account-wide
local COSTS          -- CheapFlightsCharDB.costs: this character's prices
local pending        -- { dest = name, from = name, expires = time() } : the flight to continue at the stop
local origTake       -- TakeTaxiNode as it was at PLAYER_LOGIN (with other addons' hooks on it)
local continuing     -- true while we take the onward flight ourselves

local function msg(text) print("|cff33ccffCheapFlights|r: " .. text) end
local function money(c)
  if GetCoinTextureString then return GetCoinTextureString(c) end
  local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  if g > 0 then return string.format("%dg %ds %dc", g, s, cp) end
  if s > 0 then return string.format("%ds %dc", s, cp) end
  return cp .. "c"
end

local function currentSlot()
  for i = 1, NumTaxiNodes() do
    if TaxiNodeGetType(i) == "CURRENT" then return i end
  end
end

local function slotByName(name)
  for i = 1, NumTaxiNodes() do
    if TaxiNodeName(i) == name then return i end
  end
end

-- the price list of the flight master you stand at
local function record()
  local cur = currentSlot()
  if not cur then return end
  local list = {}
  for i = 1, NumTaxiNodes() do
    if TaxiNodeGetType(i) == "REACHABLE" then
      local cost = TaxiNodeCost(i)
      if type(cost) == "number" then list[TaxiNodeName(i)] = cost end
    end
  end
  COSTS[TaxiNodeName(cur)] = list
end

-- the cheapest known stop for flying to slot dest: stopSlot, total, direct (nil if nothing beats direct enough)
local function bestStop(dest)
  local cur = currentSlot()
  if not cur or dest == cur then return nil end
  local destName = TaxiNodeName(dest)
  local direct = TaxiNodeCost(dest)
  if type(direct) ~= "number" or direct <= 0 then return nil end
  local best, bestTotal
  for i = 1, NumTaxiNodes() do
    if i ~= dest and i ~= cur and TaxiNodeGetType(i) == "REACHABLE" then
      local from = COSTS[TaxiNodeName(i)]
      local leg2 = from and from[destName]
      local leg1 = TaxiNodeCost(i)
      if leg2 and type(leg1) == "number" then
        local total = leg1 + leg2
        if not bestTotal or total < bestTotal then best, bestTotal = i, total end
      end
    end
  end
  if not best then return nil end
  local saved = direct - bestTotal
  if saved < DB.minCopper or saved * 100 < direct * DB.minPct then return nil end
  return best, bestTotal, direct
end

local function fromGuide()
  local stack = debugstack and debugstack(2) or ""
  return stack:find("RXPGuides", 1, true) or stack:find("ZygorGuides", 1, true)
end

local function take(slot, ...)
  if GetNumRoutes then GetNumRoutes(slot) end -- the client wants the route looked up before TakeTaxiNode
  return origTake(slot, ...)
end

local function wrapped(slot, ...)
  if DB.enabled and type(slot) == "number" and not IsShiftKeyDown()
      and (continuing or DB.mode == "all" or fromGuide()) then
    local ok, stop, total, direct = pcall(bestStop, slot)
    if ok and stop then
      local destName = TaxiNodeName(slot)
      pending = { dest = destName, from = TaxiNodeName(currentSlot()), expires = time() + 30 * 60 }
      msg(string.format("flying to %s first: %s in two flights instead of %s direct. Talk to the flight master there to continue to %s.",
        TaxiNodeName(stop), money(total), money(direct), destName))
      return take(stop, ...)
    end
  end
  if pending and type(slot) == "number" and TaxiNodeName(slot) == pending.dest then pending = nil end
  return origTake(slot, ...)
end

-- at the stop: continue to the destination the guide wanted
local function continueFlight()
  if not pending or UnitOnTaxi("player") or IsShiftKeyDown() then return end
  if time() > pending.expires then pending = nil; return end
  local cur = currentSlot()
  if not cur then return end
  local here = TaxiNodeName(cur)
  if here == pending.dest then pending = nil; return end
  if here == pending.from then return end -- the flight never left
  local dest = slotByName(pending.dest)
  if not dest or TaxiNodeGetType(dest) ~= "REACHABLE" then return end
  if TaxiNodeCost(dest) > GetMoney() then msg("not enough money to continue to " .. pending.dest .. "."); return end
  msg("continuing to " .. pending.dest .. ".")
  continuing = true
  local ok, err = pcall(TakeTaxiNode, dest) -- through the wrapper, so it can split again
  continuing = false
  if not ok then msg("could not continue: " .. tostring(err)) end
end

-- tooltip on the flight map: the cheaper way, for manual flying
local function addTooltipLine(slot)
  if not (DB and DB.enabled and type(slot) == "number" and GameTooltip:IsShown()) then return end
  local ok, stop, total, direct = pcall(bestStop, slot)
  if not (ok and stop) then return end
  GameTooltip:AddLine(string.format("Cheaper via %s: %s (direct %s)", TaxiNodeName(stop), money(total), money(direct)), 0.2, 0.8, 1)
  GameTooltip:Show()
end

-- Forever's stock TaxiFrame may not exist yet at PLAYER_LOGIN (ShortestPathForever hooks its buttons the same way),
-- so hook each TaxiButtonN when the map opens; and the FlightMapFrame pins, should the client use that map
local hookedButtons = {}
local function hookButtons()
  for i = 1, NumTaxiNodes() do
    local button = _G["TaxiButton" .. i]
    if button and not hookedButtons[button] then
      hookedButtons[button] = true
      button:HookScript("OnEnter", function(self) addTooltipLine(self:GetID()) end)
    end
  end
end
local pinsHooked
local function hookPins()
  if pinsHooked or not (FlightMap_FlightPointPinMixin and FlightMapFrame) then return end
  pinsHooked = true
  local function onPinEnter(pin) addTooltipLine(pin.taxiNodeData and pin.taxiNodeData.slotIndex) end
  hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseEnter", onPinEnter)  -- pins made from now on
  for pin in FlightMapFrame:EnumeratePinsByTemplate("FlightMap_FlightPointPinTemplate") do  -- pins already made
    hooksecurefunc(pin, "OnMouseEnter", onPinEnter)
  end
end

-- one chat line per map open listing the cheaper ways from here
local function announce()
  if not (DB.enabled and DB.announce) then return end
  local found = {}
  for i = 1, NumTaxiNodes() do
    if TaxiNodeGetType(i) == "REACHABLE" then
      local ok, stop, total, direct = pcall(bestStop, i)
      if ok and stop then
        local short = function(n) return (n:match("^(.-),") or n) end
        found[#found + 1] = string.format("%s via %s %s (not %s)", short(TaxiNodeName(i)), short(TaxiNodeName(stop)),
          money(total), money(direct))
      end
    end
  end
  if #found > 0 then msg("cheaper split routes: " .. table.concat(found, "; ")) end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("TAXIMAP_OPENED")
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    CheapFlightsDB = CheapFlightsDB or {}
    DB = CheapFlightsDB
    for k, v in pairs(DEFAULTS) do if DB[k] == nil then DB[k] = v end end
    -- prices are per character: reputation discounts make them differ between characters. The account-wide
    -- list of 1.0.x mixed characters' prices, so it is dropped rather than copied.
    DB.costs = nil
    CheapFlightsCharDB = CheapFlightsCharDB or {}
    CheapFlightsCharDB.costs = CheapFlightsCharDB.costs or {}
    COSTS = CheapFlightsCharDB.costs
  elseif event == "PLAYER_LOGIN" then
    -- wrap last, so the other addons' TakeTaxiNode hooks (flight timers) see the stop we really fly to
    origTake = TakeTaxiNode
    TakeTaxiNode = wrapped
  elseif event == "TAXIMAP_OPENED" and DB then
    record()
    -- the map's buttons and pins are made when it shows, after this event
    C_Timer.After(0, function() hookButtons(); hookPins() end)
    announce()
    -- a moment later, so a guide that still wants to fly from here gets in first
    if pending and DB.enabled then C_Timer.After(0.3, continueFlight) end
  end
end)

SLASH_CHEAPFLIGHTS1 = "/cheapflights"
SLASH_CHEAPFLIGHTS2 = "/cf"
SlashCmdList.CHEAPFLIGHTS = function(input)
  local cmd, arg = (input or ""):lower():match("^(%S*)%s*(%S*)")
  if cmd == "on" or cmd == "off" then
    DB.enabled = cmd == "on"
  elseif cmd == "guides" or cmd == "all" then
    DB.mode = cmd
  elseif cmd == "min" and tonumber(arg) then
    DB.minPct = tonumber(arg)
  elseif cmd == "announce" then
    DB.announce = not DB.announce
  elseif cmd == "cancel" then
    pending = nil
    msg("onward flight cancelled.")
    return
  elseif cmd == "debug" then
    -- at a flight master: what the addon sees for every destination
    local cur = NumTaxiNodes() > 0 and currentSlot()
    if not cur then msg("open a flight master's map first."); return end
    msg(string.format("here: %s; TakeTaxiNode wrapped: %s; buttons hooked: %d", TaxiNodeName(cur),
      tostring(origTake ~= nil), (function() local n = 0 for _ in pairs(hookedButtons) do n = n + 1 end return n end)()))
    for i = 1, NumTaxiNodes() do
      if TaxiNodeGetType(i) == "REACHABLE" then
        local name, direct = TaxiNodeName(i), TaxiNodeCost(i)
        local known = COSTS[name] and "prices known" or "no prices from there yet"
        local ok, stop, total = pcall(bestStop, i)
        print(string.format("  %s: %s, %s%s", name, money(direct), known,
          ok and stop and (" -> via " .. TaxiNodeName(stop) .. " " .. money(total)) or (ok and "" or (" ERROR " .. tostring(stop)))))
      end
    end
    return
  elseif cmd ~= "" then
    msg("/cf on | off | guides | all | min <percent> | announce | cancel | debug")
    return
  end
  local known = 0
  for _ in pairs(COSTS) do known = known + 1 end
  msg(string.format("%s, redirecting %s flights when they save %d%%+. Price lists known for %d flight masters.%s",
    DB.enabled and "on" or "off", DB.mode == "all" and "all" or "guide", DB.minPct, known,
    pending and (" Pending: continue to " .. pending.dest .. ".") or ""))
end
