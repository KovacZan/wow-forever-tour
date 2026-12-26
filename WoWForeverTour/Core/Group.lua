-- The five classes of the group.
local _, ns = ...
local P = ns.Planner

local function classOf(unit)
  local _, file = UnitClass(unit)
  if not file or not ns.Readable(file) then return nil end
  file = file:lower()
  for _, cls in ipairs(P.CLASSES) do
    if cls == file then return cls end
  end
end

--- Put the player into the group: into the seat with the same class, or into seat `i`.
function ns.Seat(i)
  local mine = classOf("player")
  local group = ns.me.cfg.group
  if not mine then return end
  for at, m in ipairs(group) do
    if m.cls == mine then
      group[at], group[1] = group[1], group[at]
      return
    end
  end
  group[i].cls = mine
end

--- Classes of the people in the party, you first. In a raid it's your own subgroup, as `party1` to `party4`.
function ns.PartyClasses()
  local out = { classOf("player") }
  for i = 1, 4 do
    if UnitExists("party" .. i) then out[#out + 1] = classOf("party" .. i) end
  end
  return out
end

--- Use the classes of the party. Seats of people who are still missing keep what was planned for them.
--- Returns true when that changes the plan.
function ns.TakeParty()
  local real = ns.PartyClasses()
  if #real == 0 then return false end
  local old, rest = ns.me.cfg.group, {}
  for i, m in ipairs(old) do rest[i] = m end
  local new, changed = {}, false
  for i, cls in ipairs(real) do
    -- Take over the mount from a seat with this class.
    local at
    for k, m in ipairs(rest) do
      if m.cls == cls then
        at = k
        break
      end
    end
    new[i] = at and table.remove(rest, at) or { cls = cls, mount = 100 }
    changed = changed or not at
  end
  while #new < 5 do table.insert(new, table.remove(rest, 1)) end
  for i, m in ipairs(new) do changed = changed or m.cls ~= old[i].cls end
  if changed then
    ns.me.cfg.group = new
    ns.Changed()
  end
  return changed
end

local waiting = false
local function follow()
  -- Only a full group is a plan: nobody wants a new tour with every single invitation.
  if not ns.me or not ns.me.party or #ns.PartyClasses() < 5 then return end
  if InCombatLockdown() then
    waiting = true
    return
  end
  waiting = false
  ns.TakeParty()
end
ns.Game("GROUP_ROSTER_UPDATE", function()
  ns.Fire("party")
  C_Timer.After(1, follow)
end)
ns.Game("PLAYER_REGEN_ENABLED", function()
  if waiting then follow() end
end)
