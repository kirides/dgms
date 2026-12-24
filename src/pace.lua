-- The limit of pictures per second. Fewer of them keep a phone cool; the game itself runs equally fast at any limit.
local P = { early = 0.1 } -- share of a picture's time: a little too soon is right, the display waits for its own next one
local due

-- Waits until the next picture is due. limit: pictures per second, 0 = as many as the display shows. sleep, clock: for
-- tests
function P.wait(limit, sleep, clock)
  if limit <= 0 then
    due = nil
    return
  end
  sleep, clock = sleep or love.timer.sleep, clock or love.timer.getTime
  local step, now = 1 / limit, clock()
  local rest = due and due - P.early * step - now or 0
  if rest > 0 then
    sleep(math.min(rest, step))
    now = clock()
  end
  -- a late picture is made up for by the next one, but not a whole pause
  due = (due and now - due < step and due or now) + step
end

return P
