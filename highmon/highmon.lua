-- version: 1.0
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- highmon: a tab, *highmon, with every highlight from every network in one place, after WeeChat's highmon script:
-- mentions, replies to you and private messages as they come, kicks of you and invites, each with where it happened.
-- /highmon goes to it. Closed, it comes back with the next one. Not in a channel or network: /plugin disable highmon net/#chan
isekur.setting("private", true, "n", "private messages too (off: only what mentions you)")
isekur.setting("notices", true, "n", "notices that mention you too")
isekur.setting("events", true, "n", "kicks of you and invites too")

local topic = "Highlights from every network · /highmon comes here · /clear empties it"

-- ponytail: in memory, as any tab: a restart of iSekur starts it empty (the logs have the lines)
local function line(where, t)
  t.topic, t.text = topic, "\x02[" .. where .. "]\x02 " .. t.text
  isekur.tab(t)
end

isekur.on("highlight", function(e)
  if e.private and not isekur.opt("private", e.srv) then return end
  if e.notice and not isekur.opt("notices", e.srv) then return end
  line(e.srv .. (e.private and " private" or "/" .. e.target), {nick = e.nick, text = e.text, action = e.action, notice = e.notice})
end)

isekur.on("part", function(e)
  if not (e.kick and e.self and isekur.opt("events", e.srv)) then return end
  line(e.srv .. "/" .. e.target, {text = e.by .. " kicked you" .. (e.reason ~= "" and " (" .. e.reason .. ")" or "")})
end)

isekur.on("invite", function(e)
  if isekur.opt("events", e.srv) then line(e.srv, {text = e.nick .. " invites you to " .. e.channel}) end
end)

-- there from the start: on the first tick, when the networks have their tabs, so it goes after them
local opened = false
isekur.on("tick", function()
  if not opened then opened = true; isekur.tab{topic = topic} end
end)

isekur.command("highmon", "", function(args)
  if args ~= "" then return "Usage: /highmon (its settings: /plugin set highmon)" end
  isekur.tab{topic = topic, focus = true}
end)
