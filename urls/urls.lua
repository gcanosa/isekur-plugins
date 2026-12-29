-- version: 1.1
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- urls: a tab, *urls, with every link people post on every network: when, who, which network and channel, and a number.
-- /urls goes to it, /urls list opens a window to go through them: open, read, keep, delete, copy.
-- With their numbers, one or many (12 15 20-24): /urls read marks them read (a ✓), /urls keep keeps them (a ★: neither time, nor
-- newer links, nor /clear take them out), either again: no longer; /urls del deletes them, /urls del read all the read ones.
-- A link said again in the same channel within a day isn't listed twice.
-- The links are kept on disk (urls.data, only you can read it) for `days` days, 0 until you /clear the tab. The last 2000 at most.
-- Not in a channel or network: /plugin disable urls net/#chan
isekur.setting("private", true, "n", "links in private messages too")
isekur.setting("days", 0, "g", "days a link is kept (0: until you /clear the tab, -1: never on disk)")

local MAX, DAY = 2000, 86400
local topic = "Links from every network · /urls list · /urls read, keep or del 12 · /clear forgets all but the ★"

-- the links, oldest first: n (its number, and its key on disk), at, kept, read, srv, target, nick, url, disk (it may be written)
-- and, once deleted, gone
local links, shown = {}, nil  -- shown: the day of the tab's last line
local stale = false  -- the tab doesn't show them as they are now: the next tick with no window open fills it again
local top = 0  -- the last number given

local function key(l) return string.format("%012d", l.n) end

local function erase(l)
  if isekur.store_get(key(l)) then isekur.store_set(key(l), nil) end  -- a set rewrites the file, even for nothing
end

local function save(l)
  local on = l.kept or l.disk and isekur.opt("days") >= 0  -- one you keep is written: that is what you asked for
  if on then isekur.store_set(key(l), table.concat({l.at, (l.kept and 1 or 0) + (l.read and 2 or 0), l.srv, l.target, l.nick, l.url}, "\n"))
  else erase(l) end
end

for _, k in ipairs(isekur.store_keys()) do
  local at, marks, srv, target, nick, url = isekur.store_get(k):match("^(%d+)\n([0-3])\n([^\n]*)\n([^\n]*)\n([^\n]*)\n(%S+)$")
  if at and k:match("^%d+$") then
    links[#links + 1] = {n = tonumber(k), at = tonumber(at), kept = marks % 2 == 1, read = marks >= "2",
                          srv = srv, target = target, nick = nick, url = url, disk = true}
  end
end
table.sort(links, function(a, b) return a.n < b.n end)
if #links > 0 then top = links[#links].n end

local function remove(out)  -- a set of links
  local left = {}
  for _, l in ipairs(links) do
    if out[l] then l.gone = true; erase(l) else left[#left + 1] = l end
  end
  links = left
  if #links == 0 then top = 0 end
end

-- out go those too old, too many or, with `all`, every one; never one you keep
local function forget(all)
  local days, over, out = isekur.opt("days"), #links - MAX, {}
  local before = days > 0 and isekur.time() - days * DAY or 0
  for i, l in ipairs(links) do
    if not l.kept then
      if all or i <= over or l.at < before then out[l] = true elseif days < 0 then erase(l) end
    end
  end
  if next(out) then remove(out) end
end

local function marks(l) return (l.kept and "★" or "") .. (l.read and "✓" or "") end

-- a link's line, under its day's when that is a new one: the tab's own time is only the hour
local function line(l)
  local day = isekur.date(l.at, "%Y-%m-%d")
  if day ~= shown then
    shown = day
    isekur.tab{topic = topic, text = "\x02" .. day .. "\x02", time = l.at}
  end
  isekur.tab{topic = topic, nick = l.nick, time = l.at,
             text = marks(l) .. l.n .. " \x02[" .. l.srv .. "/" .. l.target .. "]\x02 " .. l.url}
end

local function fill()
  shown, stale = nil, false
  for _, l in ipairs(links) do line(l) end
end

local function redraw()
  stale = false
  if isekur.tab() then isekur.tab{topic = topic, clear = true}; fill() end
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
  text = isekur.strip(text)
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
      top = top + 1
      local l = {n = top, at = now, srv = srv, target = target, nick = nick, url = url, disk = disk}
      links[#links + 1] = l
      save(l)
      if not isekur.tab() then open()  -- closed: the next link opens it again, with those it had
      elseif not stale then line(l) end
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
    stale = true
  end
end)

local opened, next_forget = false, 0
isekur.on("tick", function()
  if isekur.time() >= next_forget then next_forget = isekur.time() + 60; forget() end
  if not opened then opened = true; open() end  -- on the first tick the networks have their tabs, so it goes after them
  if stale and not isekur.window() then redraw() end
end)

-- the window: a tab for the unread ones, all, and the ones you keep; the newest first
local VIEWS, NONE = {"Unread", "All", "Kept"}, {"Nothing unread", "No links yet", "Nothing kept"}
-- the window's tab and its links as they show. A link that comes in meanwhile waits for your next key: the rows never move under it
local view, rows = 1, {}

local function window(near)  -- near: the cursor goes to this link or, when it isn't in this tab any more, the next one
  local count, items, subs, addr, sel = {0, #links, 0}, {}, {}, {}, nil
  local today = isekur.date(isekur.time(), "%Y-%m-%d")
  rows = {}
  for i = #links, 1, -1 do
    local l = links[i]
    if not l.read then count[1] = count[1] + 1 end
    if l.kept then count[3] = count[3] + 1 end
    if #rows < 300 and (view == 2 or view == 1 and not l.read or view == 3 and l.kept) then  -- 300: a window's most
      local at, m = isekur.date(l.at, "%Y-%m-%d %H:%M"), marks(l)
      rows[#rows + 1] = l
      items[#rows], addr[#rows] = (m ~= "" and m .. " " or "") .. l.url, l.url
      subs[#rows] = at:gsub("^" .. today:gsub("%-", "%%-") .. " ", "") .. " · " .. l.nick .. " · " .. l.srv .. "/" .. l.target .. " · " .. l.n
      if near and not sel and l.n <= near.n then sel = #rows end
    end
  end
  local tabs = {}
  for i, v in ipairs(VIEWS) do tabs[i] = v .. " " .. count[i] end
  isekur.window{title = "Links", display = {#rows > 0 and "Opening a link here marks it read" or NONE[view]}, tabs = tabs, tab = view, list = VIEWS[view],
                items = items, subs = subs, links = addr, sel = sel or near and #rows or 1,
                buttons = {"Open", "Read", "Keep", "Delete", "Copy"}, icons = {"→", "✓", "★", "✕", "❐"}}
end

isekur.on("window", function(e)
  if e.action == "tab" then view = e.index; window() return end
  local l = rows[e.index or 0]
  if not l or e.action ~= "pick" and e.action ~= "button" then return end
  local does = e.action == "pick" and "Open" or e.button  -- iSekur has opened it: it is the row's link
  if does == "Copy" then isekur.copy(l.url) return end
  if not l.gone then
    if does == "Delete" then remove{[l] = true}
    else
      if does == "Keep" then l.kept = not l.kept else l.read = does == "Open" or not l.read end
      save(l)
    end
    stale = true  -- the tab is drawn once, when the window closes
  end
  window(l)
end)

-- the links that "12 15 20-24" names, and the numbers it says one by one; nil when it isn't that
local function named(what)
  local ones, spans, out = {}, {}, {}
  for w in what:gmatch("[^%s,]+") do
    local a, b = w:match("^(%d+)%-(%d+)$")
    if a then spans[#spans + 1] = {tonumber(a), tonumber(b)}
    elseif w:match("^%d+$") then ones[tonumber(w)] = true
    else return end
  end
  for _, l in ipairs(links) do
    local is = ones[l.n]
    for _, s in ipairs(spans) do is = is or l.n >= s[1] and l.n <= s[2] end
    if is then out[#out + 1] = l end
  end
  return out, ones
end

local function del(list, ones)
  local out, n, kept = {}, 0, 0
  for _, l in ipairs(list) do
    if l.kept and not ones[l.n] then kept = kept + 1 else out[l] = true; n = n + 1 end  -- one you keep goes by its own number only
  end
  remove(out)
  return (n == 1 and next(out).url or n .. " links") .. " deleted" .. (kept > 0 and ", " .. kept .. " with a ★ stay" or "")
end

-- all of them marked, or, when they all are already, none
local function mark(list, field, yes, no)
  local on = false
  for _, l in ipairs(list) do on = on or not l[field] end
  for _, l in ipairs(list) do l[field] = on; save(l) end
  return (#list == 1 and list[1].url or #list .. " links") .. (on and yes or no)
end

isekur.command("urls", "[list | read N | keep N | del N]", function(args, srv, target)
  if args == "" then open(true) return end
  if args == "list" then
    view = 2
    for _, l in ipairs(links) do if not l.read then view = 1 end end
    window()
    return
  end
  local verb, what = args:match("^(%l+)%s+(.+)$")
  local list, ones
  if verb == "del" and what == "read" then
    list, ones = {}, {}
    for _, l in ipairs(links) do if l.read then list[#list + 1] = l end end
  elseif verb == "read" or verb == "keep" or verb == "del" then list, ones = named(what) end
  if not list then return "Usage: /urls, /urls list, /urls read|keep|del 12 15 20-24, /urls del read (settings: /plugin set urls)" end
  if #list == 0 then return "No link " .. what .. " in *urls" end
  local text = verb == "del" and del(list, ones) or verb == "keep" and mark(list, "kept", " kept ★", " not kept any more")
               or verb == "read" and mark(list, "read", " read ✓", " unread again")
  redraw()
  if srv or target ~= "*urls" then isekur.print(srv, target, text) else isekur.tab{topic = topic, text = text} end
end)
