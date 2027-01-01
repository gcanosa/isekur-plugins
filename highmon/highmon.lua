-- version: 1.3
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- highmon: a tab, *highmon, with every highlight from every network in one place, after WeeChat's highmon script:
-- mentions, replies to you and private messages as they come, /notify's "is online", kicks of you and invites, each with where it happened.
-- What it shows isn't copied to the CMD tab (`cmd` on: it is); what it doesn't, or with the plugin off, is, as always.
-- Its lines are kept on disk (highmon.data, only you can read it), so a crash or a restart doesn't lose them: `keep` says for how
-- many days, 0 until you /clear the tab. The last 2000 at most.
-- /highmon goes to it. Closed, it comes back with the next one, its lines too. Not in a channel or network: /plugin disable highmon net/#chan
isekur.setting("private", true, "n", "private messages too (off: only what mentions you)")
isekur.setting("notices", true, "n", "notices that mention you too")
isekur.setting("cmd", false, "n", "also copy them to the CMD tab, as without this plugin (if hilight_window is on)")
isekur.setting("events", true, "n", "kicks of you and invites too")
isekur.setting("keep", 0, "g", "days its lines are kept on disk (0: until you /clear the tab, -1: never on disk)")

local topic = "Highlights from every network · /highmon comes here · /clear empties it for good"

-- What the tab shows, on disk: one store key a line, numbered, so in order. ponytail: 2000 lines, the default scrollback; the
-- whole file is written each time (some 300 KB when full), an append-only one if anybody is highlighted that often
local MAX = 2000
local keys, dirty, saved_at = {}, false, 0
for _, k in ipairs(isekur.store_keys()) do if k:match("^%d+$") then keys[#keys + 1] = k end end
table.sort(keys)

local function save()
  dirty, saved_at = not isekur.store_save(), isekur.time()
end

-- too old, too many, or all of them (`all`, and keep = -1)
local function prune(all)
  local keep, n = isekur.opt("keep"), 0
  local before = keep > 0 and isekur.time() - keep * 86400 or 0
  for i, k in ipairs(keys) do
    local old = all or keep < 0 or i <= #keys - MAX or (tonumber((isekur.store_get(k) or ""):match("^%d+")) or 0) < before
    if not old then break end
    isekur.store_set(k, nil)
    n = i
  end
  if n > 0 then table.move(keys, n + 1, #keys + n, 1); dirty = true end
end

local function keep(t)
  if isekur.opt("keep") < 0 then return end
  local k = string.format("%012d", (tonumber(keys[#keys]) or 0) + 1)
  keys[#keys + 1] = k
  isekur.store_set(k, table.concat({isekur.time(), t.action and "a" or t.notice and "n" or "m", t.nick or "", t.text}, "\n"))
  dirty = true
  if #keys > MAX then prune() end
  if isekur.time() ~= saved_at then save() end  -- at once, for a crash; in a flood once a second (tick)
end

-- the tab, with what was kept when it wasn't there
local function open(focus)
  if not isekur.tab() then
    prune()
    for _, k in ipairs(keys) do
      local at, kind, nick, text = (isekur.store_get(k) or ""):match("^(%d+)\n(%a)\n([^\n]*)\n(.+)$")
      if at then isekur.tab{topic = topic, nick = nick, text = text, action = kind == "a", notice = kind == "n", time = tonumber(at)} end
    end
  end
  isekur.tab{topic = topic, focus = focus}
end

local function line(where, t, secret)
  open()
  t.topic, t.text = topic, "\x02[" .. where .. "]\x02 " .. t.text
  if not secret then keep(t) end
  isekur.tab(t)
end

-- /clear in the tab forgets them for good
isekur.on("command", function(e)
  if e.name == "clear" and not e.srv and e.target == "*highmon" then prune(true); save() end
end)

isekur.on("highlight", function(e)
  if e.private and not isekur.opt("private", e.srv) then return end
  if e.notice and not isekur.opt("notices", e.srv) then return end
  local tab = e.private and e.nick or e.target  -- none: /notify's "bob is online". Up to 0.6.3 a private notice's target is the tab it is in
  line(e.srv .. (tab and "/" .. tab or ""), {nick = e.nick, text = e.text, action = e.action, notice = e.notice},
       e.saved == false)  -- a network with log and keep_history off: nothing of it on disk
  return not isekur.opt("cmd", e.srv)  -- true: ours, no copy in the CMD tab
end)

isekur.on("part", function(e)
  if not (e.kick and e.self and isekur.opt("events", e.srv)) then return end
  line(e.srv .. "/" .. e.target, {text = e.by .. " kicked you" .. (e.reason ~= "" and " (" .. e.reason .. ")" or "")})
end)

isekur.on("invite", function(e)
  if isekur.opt("events", e.srv) then line(e.srv, {text = e.nick .. " invites you to " .. e.channel}) end
end)

-- there from the start: on the first tick, when the networks have their tabs, so it goes after them
local opened, next_prune = false, 0
isekur.on("tick", function()
  if not opened then opened = true; open() end
  if isekur.time() >= next_prune then next_prune = isekur.time() + 60; prune() end
  if dirty then save() end
end)

isekur.command("highmon", "", function(args)
  if args ~= "" then return "Usage: /highmon (its settings: /plugin set highmon)" end
  open(true)
end)
