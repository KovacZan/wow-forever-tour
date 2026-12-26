-- Compares the tour planner with the one on the website.
--
--   lua5.1 tests/planner.lua [parts] [part]     for example "4 0" for the first quarter of the tours
local here = arg[0]:match("^(.*)/[^/]*$") or "."
local ns = {}
for _, file in ipairs({ "Data/Dungeons", "Data/Routes", "Data/Travel", "Data/Market", "Planner/Config", "Planner/Options", "Planner/Network", "Planner/Router", "Planner/Plan" }) do
  assert(loadfile(here .. "/../WoWForeverTour/" .. file .. ".lua"))("WoWForeverTour", ns)
end
local P = ns.Planner
local golden = assert(loadfile(here .. "/golden.lua"))()
local parts, part = tonumber(arg[1] or 1), tonumber(arg[2] or 0)

local failed, checked, slowest = 0, 0, 0
local function check(ok, name, ...)
  checked = checked + 1
  if not ok then
    failed = failed + 1
    print("FAILED " .. name, ...)
  end
end
local function near(a, b, d) return math.abs(a - b) <= d end

for i, case in ipairs(golden.cases) do
  if i % parts == part then
    local want, goal = case.want, case.cfg.goal
    P.Forget()
    local t = os.clock()
    local p = P.Plan(case.cfg)
    slowest = math.max(slowest, os.clock() - t)
    local name = ("tour %d (%s, %s, %s h)"):format(i, case.cfg.faction, goal, tostring(case.cfg.hours or "-"))
    local extra, sum, last = 0, 0, 0
    for _, s in ipairs(p.stops) do
      extra = extra + s.stop.extra
      sum = sum + s.travel.sec + s.stop.sec
      check(s.arrive >= last - 1e-6 and s.leave > s.arrive, name .. ": times go forward")
      last = s.leave
    end
    check(near(sum, p.sec, 0.01), name .. ": legs add up", sum, p.sec)
    check(p.empty == want.empty, name .. ": empty", p.empty, want.empty)
    check(p.start == (want.start or ""), name .. ": start", p.start, want.start)
    if goal ~= "all" then check(p.sec <= P.Settings(case.cfg).hours * 3600 + 1, name .. ": inside the limit", p.sec) end
    local skipped = {}
    for id in pairs(p.skipped) do skipped[#skipped + 1] = id end
    table.sort(skipped)
    check(table.concat(skipped, " ") == table.concat(want.skipped, " "), name .. ": skipped wings", table.concat(skipped, " "))
    if goal == "gold" then
      -- Tours less than 5 silver apart count as equal.
      check(p.value > want.value - 0.0501, name .. ": value", p.value, want.value)
    else
      local mine, theirs = p.reals + extra * 0.001, want.reals + want.extra * 0.001
      check(mine >= theirs - 1e-9, name .. ": Reals", mine, theirs)
      if near(mine, theirs, 1e-9) then check(p.sec <= want.sec + 60, name .. ": time", p.sec, want.sec) end
    end
    if goal == "all" then check(near(p.sec, want.sec, 0.01) and near(p.gold, want.gold, 0.001), name .. ": same tour", p.sec, want.sec, p.gold, want.gold) end
  end
end

if part == 0 then
  P.Forget()
  for _, goal in ipairs({ "gold", "reals" }) do
    local curve, want = P.Curve({}, goal), golden.curves[goal]
    check(#curve * 2 == #want, goal .. " curve: length", #curve, #want / 2)
    for k, q in ipairs(curve) do
      check(near(q.h, want[2 * k - 1], 1e-9) and near(q.v, want[2 * k], 0.002), goal .. " curve", q.h, q.v, want[2 * k])
    end
  end
  for k, team in ipairs(golden.teams) do
    local p = P.Plan(team.cfg)
    local worth = P.Worth(p)
    for i, w in ipairs(worth) do
      local want = team.worth[i]
      check((near(w.sec, want.sec, 0.01) or want.sec == -1 and w.sec == math.huge) and w.lost == want.lost, ("group %d: worth of member %d"):format(k, i), w.sec, want.sec, w.lost, want.lost)
    end
    local swaps = P.Swaps(p, worth)
    check(#swaps == #team.swaps, ("group %d: number of better classes"):format(k), #swaps, #team.swaps)
    for i, s in ipairs(swaps) do
      local want = team.swaps[i] or {}
      check(s.i == want.i and s.cls == want.cls and near(s.sec, want.sec, 0.01), ("group %d: better class"):format(k), s.i, s.cls, s.sec, want.i, want.cls, want.sec)
    end
  end
  -- Plans in steps: the pause between two steps must not change the result.
  P.Forget()
  local whole = P.Plan({ goal = "gold", hours = 5 })
  P.Forget()
  local breathe, steps = P.Breathe, 0
  P.Breathe = coroutine.yield
  local run, result = coroutine.create(function() return P.Plan({ goal = "gold", hours = 5 }) end), nil
  while coroutine.status(run) ~= "dead" do
    local ok, p = coroutine.resume(run)
    assert(ok, p)
    steps, result = steps + 1, p or result
  end
  P.Breathe = breathe
  check(steps > 100, "planner pauses", steps)
  check(result.sec == whole.sec and result.value == whole.value, "same tour in steps", result.sec, whole.sec)
end

print(("%d checks, %d failed, slowest tour %.0f ms"):format(checked, failed, slowest * 1000))
os.exit(failed == 0 and 0 or 1)
