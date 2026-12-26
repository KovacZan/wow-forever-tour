-- Long calculations in small steps, so that the game keeps its frame rate.
local _, ns = ...
local P = ns.Planner

local BUDGET = 6 -- milliseconds per frame
local queue, running, ends = {}, nil, 0
local frame = CreateFrame("Frame")
frame:Hide()

-- The planner calls this between two steps.
P.Breathe = function()
  if running and coroutine.running() == running.co and debugprofilestop() > ends then coroutine.yield() end
end

frame:SetScript("OnUpdate", function()
  ends = debugprofilestop() + BUDGET
  repeat
    if not running then
      running = table.remove(queue, 1)
      if not running then return frame:Hide() end
      running.co = coroutine.create(running.fn)
    end
    local job = running
    local ok, result = coroutine.resume(job.co)
    if not ok then
      running = nil
      geterrorhandler()(result)
    elseif coroutine.status(job.co) == "dead" then
      running = nil
      job.done(result)
    end
  until debugprofilestop() > ends
end)

--- Run `fn` in the background and give its result to `done`. A new job replaces the older ones with the same name.
function ns.Work(fn, done, name)
  for i = #queue, 1, -1 do
    if name and queue[i].name == name then table.remove(queue, i) end
  end
  if name and running and running.name == name and coroutine.running() ~= running.co then running = nil end
  table.insert(queue, { fn = fn, done = done, name = name })
  frame:Show()
end
