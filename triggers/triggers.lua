-- version: 1.0
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- triggers: rules of your own, "when somebody says this, do that": highlight the line, hide it, answer, or run a /command.
--   /trigger add release -> highlight
--   /trigger add in:libera/#help how do i register* -> say $nick: /msg NickServ help register
--   /trigger add account:alice !op* -> /mode $channel +o $nick
-- /trigger opens the list: edit, turn on and off, delete, new. /trigger test some words: which rules they would set off.
-- What to look for: a word or phrase, anywhere in the message; with a * (any text) or a ? (one character) in it, the whole message.
-- Before it, as you need: in: (a network, #channel, network/#channel or private; more with commas), from: (a nick, or a mask as
-- *!*@example.org) and account: (who is logged in to services as that: a nick can be taken, an account can't).
-- After the ->: highlight, hide, say text or a /command, more with &&. In them $nick is who said it, $me you, $channel, $server,
-- $text what they said and $1 to $9 what each * was.
-- Nothing answers you, a notice or old messages from the server's history.
isekur.setting("wait", 10, "g", "seconds before a rule answers or runs its command again in the same tab")
isekur.setting("most", 10, "g", "times a rule may do that in 10 minutes, so two bots can't keep each other talking")

local USAGE = "Usage: /trigger, /trigger add [in:#channel] [from:nick] words -> highlight, hide, say text or /command; edit N rule, del N, on N, off N, test words"
local REFUSED = {plugin = 1, plugins = 1, exec = 1, sh = 1, backup = 1, restore = 1, alias = 1, perform = 1, upload = 1}  -- iSekur runs none of them for a plugin

local rules = {}  -- in order: text, on, where, from, account, word or segs, mark, hide, acts; count, last and times: what it did

-- lower case. ponytail: ASCII and Western European letters; the rest must be written as people type them
local function lower(s) return (s:lower():gsub("\195([\128-\150\152-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end)) end

-- the pieces between the *s, as Lua patterns. Each is looked for once, left to right: no text can make it slow
local function pieces(glob)
  local out = {}
  for s in (glob .. "*"):gmatch("([^*]*)%*") do out[#out + 1] = s:gsub("%p", "%%%0"):gsub("%%%?", utf8.charpattern) end
  return out
end

-- what each * was, nil when it isn't that. low: text in lower case, as long as it
local function glob(segs, low, text)
  local was, pos = {}, 1
  for i, s in ipairs(segs) do
    local a, b = low:find((i == 1 and "^" or "") .. s .. (i == #segs and "$" or ""), pos)
    if not a then return nil end
    if i > 1 then was[i - 1] = text:sub(pos, a - 1) end
    pos = b + 1
  end
  return was
end

local function letter(c) return c:find("[%w_\128-\255]") ~= nil end
local function said(word, low)  -- as a whole word, anywhere
  local a, b = low:find(word, 1, true)
  while a do
    if not (letter(word:sub(1, 1)) and letter(low:sub(a - 1, a - 1))) and not (letter(word:sub(-1)) and letter(low:sub(b + 1, b + 1))) then return true end
    a, b = low:find(word, a + 1, true)
  end
  return false
end

local function list(s)
  local out = {}
  for w in s:gmatch("[^,]+") do out[#out + 1] = w end
  return out
end

local function parse(text)  -- a rule, or nil and why
  local what, does = text:match("^%s*(.-)%s+%->%s*(.-)%s*$")
  if not what then return nil, "A rule is what they say, -> and what to do: release -> highlight" end
  if #text > 300 then return nil, "Too long: 300 characters at most" end
  local r = {text = what .. " -> " .. does, on = true, acts = {}, count = 0, last = {}, times = {}}
  while true do
    local key, value, rest = what:match("^(%l+):(%S+)%s*(.*)$")
    if key == "in" then r.where = list(lower(value))
    elseif key == "from" then
      r.from = {}
      for _, m in ipairs(list(lower(value))) do r.from[#r.from + 1] = {full = m:find("[!@]") ~= nil, segs = pieces(m)} end
    elseif key == "account" then r.account = list(lower(value))
    else break end
    what = rest
  end
  if what == "" then return nil, "What should they say? * is anything" end
  what = lower(what)
  if what:find("[*?]") then
    r.segs = pieces(what)
    if #r.segs > 10 then return nil, "Too many *: 9 at most" end
  else r.word = what end
  for act in (does .. " && "):gmatch("(.-)%s+&&%s+") do
    local cmd, words = act:match("^/([%a][%w_%-]*)"), act:match("^say%s+(.+)$")
    if act == "highlight" then r.mark = true
    elseif act == "hide" then r.hide = true
    elseif words then r.acts[#r.acts + 1] = {say = words}
    elseif cmd and REFUSED[cmd:lower()] then return nil, "/" .. cmd .. " can't be run by a plugin"
    elseif cmd then r.acts[#r.acts + 1] = {run = act}  -- its name is yours, written out: nobody's words choose the command
    else return nil, "After the ->: highlight, hide, say text or a /command, more with &&" end
  end
  return r
end

local function store()
  local out = {}
  for i, r in ipairs(rules) do out[i] = (r.on and "+" or "-") .. r.text end
  isekur.store_set("rules", #out > 0 and table.concat(out, "\n") or nil)
end

for l in (isekur.store_get("rules") or ""):gmatch("[^\n]+") do
  local r = parse(l:sub(2)) or {text = l:sub(2), broken = true, count = 0}  -- one this version can't read stays in the list, off
  r.on = l:sub(1, 1) == "+" and not r.broken
  rules[#rules + 1] = r
end

local function any(of, fn)
  if not of then return true end
  for _, v in ipairs(of) do if fn(v) then return true end end
  return false
end

local function here(r, srv, target)
  local net, tab, chan = lower(srv), lower(target), isekur.is_chan(srv, target)
  return any(r.where, function(w)
    return w == net or w == net .. "/" .. tab or chan and w == tab or not chan and (w == "private" or w == net .. "/private")
  end)
end

local function hits(r, low, text)
  if r.word then return said(r.word, low) and {} or nil end
  return glob(r.segs, low, text)
end

local function by(r, e)
  local nick, account = lower(e.nick), lower(e.account)
  return any(r.from, function(m) return glob(m.segs, m.full and nick .. "!" .. lower(e.host) or nick, "") end)
     and any(r.account, function(a) return a == account end)
end

local function plain(text) return (isekur.strip(text):gsub("%c", " ")) end

local function fill(s, e, text, was)  -- in one go: a $ in what they said stays as it is
  local vars = {nick = e.nick, me = isekur.me(e.srv) or "", channel = isekur.is_chan(e.srv, e.target) and e.target or "", server = e.srv, text = text}
  return (s:gsub("%$(%w+)", function(k)
    local n, rest = k:match("^([1-9])(.*)$")
    if n then return (was[tonumber(n)] or "") .. rest end
    return vars[k]
  end))
end

local function may(i, r, e)
  local now, tab = isekur.time(), e.srv .. "/" .. lower(e.target)
  if r.last[tab] and now - r.last[tab] < isekur.opt("wait") then return false end
  while r.times[1] and now - r.times[1] >= 600 do table.remove(r.times, 1) end
  if #r.times >= isekur.opt("most") then
    if not r.told then isekur.print(nil, nil, "Trigger " .. i .. " rests for some minutes, it ran " .. #r.times .. " times in 10: " .. r.text, true) end
    r.told = true
    return false
  end
  r.told, r.last[tab], r.times[#r.times + 1] = false, now, now
  return true
end

isekur.on("message", function(e)
  if e.self then return end
  local hide, mark, text, low = false, false, nil, nil
  for i, r in ipairs(rules) do
    if r.on and here(r, e.srv, e.target) then
      if not text then text = plain(e.text); low = lower(text) end
      local was = hits(r, low, text)
      if was and by(r, e) then
        r.count = r.count + 1
        hide, mark = hide or r.hide, mark or r.mark
        if #r.acts > 0 and not e.notice and may(i, r, e) then  -- a notice is never answered: that is what bots use them for
          for _, a in ipairs(r.acts) do
            if a.say then isekur.say(e.srv, e.target, fill(a.say, e, text, was))
            else isekur.exec(e.srv, e.target, fill(a.run, e, text, was)) end
          end
        end
      end
    end
  end
  if hide then return true end
  if mark then return "highlight" end
end)

local function window(sel)
  local items, subs = {}, {}
  for i, r in ipairs(rules) do
    items[i] = r.text
    subs[i] = i .. " · " .. (r.broken and "can't be read" or r.on and "on" or "off") .. (r.count > 0 and " · matched " .. r.count .. (r.count == 1 and " time" or " times") or "")
  end
  isekur.window{title = "Triggers", display = {#rules > 0 and "What they say -> what to do" or "No rules yet: New adds one"}, items = items, subs = subs, list = "rules",
                sel = math.max(1, math.min(sel or 1, #rules)), buttons = {"Edit", "On/Off", "Delete", "New"}, icons = {"✎", "◐", "✕", "+"}}
end

-- the box where a rule is written: number i, or a new one. why: what was wrong with it
local function ask(i, value, why)
  isekur.window(false)
  isekur.choose{id = tostring(i or "new"), title = i and "Trigger " .. i or "New trigger", input = "Rule", value = value or "", items = {"Save"},
                text = {why and "!" .. why or "release -> highlight", "in:#help from:nick how do i * -> say $nick: see /help $1", "highlight, hide, say text or /command, more with &&"}}
end

local function flip(r, on)  -- nil, or why not
  if r.broken then return "That rule can't be read: edit it" end
  r.on = on
  store()
end

local function put(i, text)  -- the rule's number, or nil and why
  local r, why = parse(text)
  if not r then return nil, why end
  if i and not rules[i].broken then r.on = rules[i].on end
  i = i or #rules + 1
  rules[i] = r
  store()
  return i
end

isekur.on("choice", function(e)
  local i = tonumber(e.id)
  if i and not rules[i] then return end
  if e.index > 0 then
    local n, why = put(i, e.text)
    if not n then ask(i, e.text, why) return end
    i = n
  end
  window(i)
end)

isekur.on("window", function(e)
  local i = e.index or 0
  local r = rules[i]
  if e.button == "New" then ask()
  elseif not r then return
  elseif e.action == "pick" or e.button == "Edit" then ask(i, r.text)
  elseif e.button == "On/Off" then
    local why = flip(r, not r.on)
    if why then ask(i, r.text, why) else window(i) end
  elseif e.button == "Delete" then
    table.remove(rules, i)
    store()
    isekur.print(nil, nil, "Trigger deleted: " .. r.text)  -- there to be typed again
    window(i)
  end
end)

isekur.command("trigger", "[add rule | edit N rule | del N | on N | off N | test words]", function(args, srv, target)
  local verb, rest = args:match("^(%a*)%s*(.-)%s*$")
  local function tell(text) isekur.print(srv, target, text) end
  if args == "" then window() return end
  if verb == "add" then
    local i, why = put(nil, rest)
    if not i then return why end
    tell("Trigger " .. i .. ": " .. rules[i].text)
    return
  end
  if verb == "test" and rest ~= "" then
    local text, n = plain(rest), 0
    for i, r in ipairs(rules) do
      local was = r.on and (not srv or here(r, srv, target)) and hits(r, lower(text), text)
      if was then n = n + 1; tell("Trigger " .. i .. " would: " .. r.text .. ((r.from or r.account) and " (said by them)" or "")) end
    end
    if n == 0 then tell("No trigger" .. (srv and " here" or "")) end
    return
  end
  local num, text = rest:match("^(%d+)%s*(.*)$")
  local i = tonumber(num)
  if not i or not (verb == "edit" or verb == "del" or verb == "on" or verb == "off") then return USAGE end
  if not rules[i] then return "No trigger " .. i .. ": /trigger lists them" end
  if verb == "edit" then
    if text == "" then ask(i, rules[i].text) return end
    local ok, why = put(i, text)
    if not ok then return why end
    tell("Trigger " .. i .. ": " .. rules[i].text)
  elseif verb == "del" then tell("Trigger deleted: " .. table.remove(rules, i).text) store()
  else
    local why = flip(rules[i], verb == "on")
    if why then return why end
    tell("Trigger " .. i .. " " .. verb .. ": " .. rules[i].text)
  end
end)
