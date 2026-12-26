-- The shortest way between any two places, over flights, roads, boats and zeppelins of one side.
local _, ns = ...
local P = ns.Planner

local huge = math.huge

--- hubs and doors of one side, and `dist` and `path` between them for each mount speed.
function P.Network(cfg)
  local T = ns.Data.travel
  local side = cfg.faction
  local ids, ix, inns, capitals = {}, {}, {}, {}
  for _, id in ipairs(T.hubOrder) do
    local h = T.hubs[id]
    if h.f == side or h.f == "B" then
      ids[#ids + 1] = id
      if h.inn then inns[#inns + 1] = id end
      -- Cities a mage can open a portal to.
      if h.port then capitals[#capitals + 1] = id end
    end
  end
  for _, id in ipairs(T.doorOrder) do ids[#ids + 1] = id end
  for i, id in ipairs(ids) do ix[id] = i end
  local n = #ids

  local function solve(speed)
    local d, via, edges = {}, {}, {}
    for i = 1, n do
      d[i], via[i], edges[i] = {}, {}, {}
      for j = 1, n do d[i][j] = i == j and 0 or huge end
    end
    local function edge(a, b, s, k)
      local i, j = ix[a], ix[b]
      if not i or not j or s >= d[i][j] then return end
      d[i][j] = s
      via[i][j] = j
      edges[i][j] = { k = k, s = s }
    end
    for _, f in ipairs(ns.Data.flights[side]) do
      for q = 1, #f.to, 2 do edge(f.a, f.to[q], f.to[q + 1] + T.cast.board, "fly") end
    end
    for _, r in ipairs(T.roads) do
      edge(r[1], r[2], r[3] / speed, "ride")
      edge(r[2], r[1], r[3] / speed, "ride")
    end
    for _, l in ipairs(T.links) do
      if l.f == side or l.f == "B" then
        edge(l.a, l.b, l.s, l.k)
        if not l.one then edge(l.b, l.a, l.s, l.k) end
      end
    end
    for k = 1, n do
      local dk = d[k]
      for i = 1, n do
        local di = d[i]
        local ik = di[k]
        if ik < huge then
          local vi = via[i]
          for j = 1, n do
            local t = ik + dk[j]
            if t < di[j] - 1e-9 then
              di[j] = t
              vi[j] = vi[k]
            end
          end
        end
      end
      P.Breathe()
    end
    return { d = d, via = via, edges = edges }
  end

  local nets = {}
  local function net(mount)
    nets[mount] = nets[mount] or solve(mount == 60 and T.speed.slow or T.speed.fast)
    return nets[mount]
  end

  local self = { inns = inns, capitals = capitals }

  function self.has(id) return ix[id] ~= nil end

  --- Seconds between two places with no cooldowns used.
  function self.dist(mount, a, b)
    return net(mount).d[ix[a]][ix[b]]
  end

  --- The same way, piece by piece: { k = kind, a = from, b = to, s = seconds, via = flight masters on the way }
  function self.path(mount, a, b)
    local q = net(mount)
    local out = {}
    local i, j = ix[a], ix[b]
    local guard = 0
    while i ~= j and guard < 60 do
      guard = guard + 1
      local k = q.via[i][j]
      local e = k and q.edges[i][k]
      if not e then return {} end
      local last = out[#out]
      if last and last.k == "fly" and e.k == "fly" then
        last.via = last.via or {}
        table.insert(last.via, last.b)
        last.b = ids[k]
        last.s = last.s + e.s
      else
        out[#out + 1] = { k = e.k, a = ids[i], b = ids[k], s = e.s }
      end
      i = k
    end
    return out
  end

  return self
end
