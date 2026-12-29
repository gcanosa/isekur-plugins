-- version: 1.0
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- urls: a tab, *urls, with every link people post on every network: when, who, which network and channel, and a number.
-- /urls goes to it. /urls keep 12 keeps link 12 (a ★): neither time, nor newer links, nor /clear take it out; again: no longer.
-- A link said again in the same channel within a day isn't listed twice.
-- The links are kept on disk (urls.data, only you can read it) for `days` days, 0 until you /clear the tab. The last 2000 at most.
-- Not in a channel or network: /plugin disable urls net/#chan
isekur.setting("private", true, "n", "links in private messages too")
isekur.setting("days", 0, "g", "days a link is kept (0: until you /clear the tab, -1: never on disk)")

local MAX, DAY = 2000, 86400
local topic = "Links from every network · /urls keep 12 keeps number 12 · /clear forgets the others for good"

-- the links, oldest first: n (its number, and its key on disk), at, kept, srv, target, nick, url and disk (it may be written)
local links, shown = {}, nil  -- shown: the day of the tab's last line
local cleared = false  -- /clear was typed in the tab: the next tick fills it again

local function key(l) return string.format("%012d", l.n) end

local function erase(l)
  if isekur.store_get(key(l)) then isekur.store_set(key(l), nil) end  -- a set rewrites the file, even for nothing
end

local function save(l)
  local on = l.kept or l.disk and isekur.opt("days") >= 0  -- one you keep is written: that is what you asked for
  if on then isekur.store_set(key(l), table.concat({l.at, l.kept and 1 or 0, l.srv, l.target, l.nick, l.url}, "\n"))
  else erase(l) end
end

for _, k in ipairs(isekur.store_keys()) do
  local at, kept, srv, target, nick, url = isekur.store_get(k):match("^(%d+)\n([01])\n([^\n]*)\n([^\n]*)\n([^\n]*)\n(%S+)$")
  if at and k:match("^%d+$") then
    links[#links + 1] = {n = tonumber(k), at = tonumber(at), kept = kept == "1", srv = srv, target = target, nick = nick, url = url, disk = true}
  end
end
table.sort(links, function(a, b) return a.n < b.n end)

-- out go those too old, too many or, with `all`, every one; never one you keep
local function forget(all)
  local days, over, left = isekur.opt("days"), #links - MAX, {}
  local before = days > 0 and isekur.time() - days * DAY or 0
  for i, l in ipairs(links) do
    local out = not l.kept and (all or i <= over or l.at < before)
    if not out then left[#left + 1] = l end
    if out or days < 0 and not l.kept then erase(l) end
  end
  links = left
end

-- a link's line, under its day's when that is a new one: the tab's own time is only the hour
local function line(l)
  local day = isekur.date(l.at, "%Y-%m-%d")
  if day ~= shown then
    shown = day
    isekur.tab{topic = topic, text = "\x02" .. day .. "\x02", time = l.at}
  end
  isekur.tab{topic = topic, nick = l.nick, time = l.at,
             text = (l.kept and "★" or "") .. l.n .. " \x02[" .. l.srv .. "/" .. l.target .. "]\x02 " .. l.url}
end

local function fill()
  shown, cleared = nil, false
  for _, l in ipairs(links) do line(l) end
end

local function open(focus)
  if not isekur.tab() then fill() end
  isekur.tab{topic = topic, focus = focus}
end

-- it ends in a bracket it didn't open
local function extra(u, open, close)
  return u:find(close .. "$") and select(2, u:gsub(close, "")) > select(2, u:gsub(open, ""))
end

-- the links in a message, without its formatting or the punctuation around them; www.x.org is https://www.x.org
local function find(text)
  text = text:gsub("\x03%d%d?,%d%d?", ""):gsub("\x03%d%d?", ""):gsub("\x04%x%x%x%x%x%x,%x%x%x%x%x%x", ""):gsub("\x04%x%x%x%x%x%x", "")
             :gsub("[\x02\x03\x04\x0f\x11\x16\x1d\x1e\x1f]", "")
  local out = {}
  for word in text:gmatch("[^%s%c<>\"]+") do
    local at = word:lower():find("%f[%w]https?://")
    local u = at and word:sub(at) or word:match("^[%(%['`]*([wW][wW][wW]%.[%w%-]+%.%a.*)$")
    if u then
      if not at then u = "https://" .. u end
      local was
      repeat  -- "(see https://x.org/a_(b))." keeps the link's own brackets
        was = u
        u = u:gsub("[%.,;:!%?'`%*]+$", "")
        if extra(u, "%(", "%)") or extra(u, "%[", "%]") then u = u:sub(1, -2) end
      until u == was
      if #u <= 2000 and u:match("^%a+://[^/]") then out[#out + 1] = u end
    end
  end
  return out
end

local function add(srv, target, nick, text, disk)
  local now = isekur.time()
  for _, url in ipairs(find(text)) do
    local again = false
    for i = #links, 1, -1 do
      local l = links[i]
      if again or l.at < now - DAY then break end
      again = l.url == url and l.srv == srv and l.target == target
    end
    if not again then
      local l = {n = #links > 0 and links[#links].n + 1 or 1, at = now, srv = srv, target = target, nick = nick, url = url, disk = disk}
      links[#links + 1] = l
      save(l)
      if not isekur.tab() then open()  -- closed: the next link opens it again, with those it had
      elseif not cleared then line(l) end
    end
  end
  if #links > MAX then forget() end
end

-- a private message comes with "highlight", once it is shown: "message" also has those another plugin holds (pmguard)
isekur.on("message", function(e)
  if isekur.is_chan(e.srv, e.target) or e.self and not e.notice and isekur.opt("private", e.srv) then
    add(e.srv, e.target, e.nick, e.text, e.saved)
  end
end)

isekur.on("highlight", function(e)
  if e.private and not e.notice and isekur.opt("private", e.srv) then
    add(e.srv, e.target, e.nick, e.text:gsub("\x1d\x0314↪ .-\x0f ", "", 1), e.saved)  -- without what it replies to
  end
end)

-- /clear in the tab: iSekur empties it after this, and the next tick puts back the ones you keep
isekur.on("command", function(e)
  if e.name == "clear" and not e.srv and e.target == "*urls" then
    forget(true)
    cleared = true
  end
end)

local opened, next_forget = false, 0
isekur.on("tick", function()
  if isekur.time() >= next_forget then next_forget = isekur.time() + 60; forget() end
  if not opened then opened = true; open() end  -- on the first tick the networks have their tabs, so it goes after them
  if cleared and isekur.tab() then fill() end
end)

isekur.command("urls", "[keep number]", function(args, srv, target)
  if args == "" then open(true) return end
  local n = tonumber(args:match("^keep%s+(%d+)$"))
  if not n then return "Usage: /urls goes to the tab, /urls keep 12 keeps link 12, again: no longer (settings: /plugin set urls)" end
  for _, l in ipairs(links) do
    if l.n == n then
      l.kept = not l.kept
      save(l)
      local text = (l.kept and "★" .. n .. " kept: " or n .. " not kept any more: ") .. l.url
      open()
      isekur.tab{topic = topic, text = text}
      if srv or target ~= "*urls" then isekur.print(srv, target, text) end
      return
    end
  end
  return "No link " .. n .. " in *urls"
end)
