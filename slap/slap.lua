-- version: 1.0
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- slap.lua: /slap nick..., with your own slappers, after LordYuuma's Slapper for HexChat
-- (github.com/LordYuuma/Slapper), written anew. A slapper is a set of keys:
--   command.<name>   run on every slap, in the names' alphabetical order: "me ..." or "say ..." only
--   optional.<name>  run after those when asked for with -o name
--   format, and      how each target looks ("{target}") and the word before the last one
--   anything else    a replacement: {fish}
-- {targets}, {nick} (yours), {count usages}, {count targets} and {random fish} are filled in by the plugin.
-- Built in: trout (the classic) and fish (a random one).
isekur.setting("slapper", "trout", "c", "the slapper /slap uses without -s (/slap -l lists them)")
isekur.setting("slapback", false, "c", "slap back whoever slaps you in a channel (once per person in 10 minutes)")

local BUILTIN = {trout = {
  format = "{target}", ["and"] = "and", fish = "large trout", fish2 = "slightly smaller trout",
  ["command.default"] = "me slaps {targets} around a bit with a {fish}",
  ["optional.again"] = "me then uses a {fish2} to slap {targets} again",
  ["optional.count"] = "me has slapped {count targets} time(s) with a {fish}",
}, fish = {  -- a different fish every slap
  ["command.default"] = "me slaps {targets} around a bit with a large {random fish}",
  ["optional.again"] = "me then slaps {targets} again with the same {random fish}",
}}

-- {random fish}: one of these, the same one through a whole slap
local FISH = {}
for f in ([[
  alligator gar, anglerfish, arapaima, archerfish, barracuda, basking shark, batfish, blobfish, blowfish, bluefin
  tuna, boarfish, Bombay duck, bonefish, boxfish, butterfly ray, catfish, clownfish, coelacanth, coffinfish,
  cookie-cutter shark, cowfish, cutlassfish, dogfish, Dolly Varden trout, electric eel, elephantnose fish,
  fangtooth, filefish, flashlight fish, flying fish, footballfish, four-eyed fish, frilled shark, frogfish, goblin
  shark, goldfish, goosefish, great white shark, grunt, hagfish, halibut, hammerhead shark, John Dory, lamprey,
  lionfish, lumpsucker, lungfish, mackerel, monkfish, moray eel, mudskipper, mullet, oarfish, opah, paddlefish,
  piranha, porcupinefish, pufferfish, remora, sailfish, sardine, sawfish, sea toad, slimehead, stargazer,
  stonefish, sturgeon, swordfish, tripod fish, trumpetfish, unicorn fish, viperfish, wahoo, wels catfish, whale
  shark, wobbegong, zebra danio
]]):gsub("%s+", " "):gmatch("[^,]+") do FISH[#FISH + 1] = f:match("^%s*(.-)%s*$") end

local HELP = {
  "/slap [options] nick ...",
  "  -s slapper      use that slapper",
  "  -r              a random slapper",
  "  -c a,b          a random one of these",
  "  -o optional     also run that optional (repeatable): -o again -o count",
  "  -d key value    another value for {key} this time (repeatable); \"quotes\" for spaces",
  "  -t              show it here, send nothing",
  "  -l              list the slappers",
  "  -p slapper      show a slapper's keys",
  "  -e slapper key value    set a key (a new name makes a new slapper); no value: remove the key",
  "  -e slapper              remove your changes to it (a slapper of yours: all of it)",
}

-- the slapper's keys: the built-in ones, with yours on top; nil when there's no such slapper
local function config(name)
  local c, found = {}, BUILTIN[name] ~= nil
  for k, v in pairs(BUILTIN[name] or {}) do c[k] = v end
  local prefix = "s." .. name .. "."
  for _, k in ipairs(isekur.store_keys()) do
    if k:sub(1, #prefix) == prefix then c[k:sub(#prefix + 1)], found = isekur.store_get(k), true end
  end
  return found and c or nil
end

local function names()
  local set, out = {}, {}
  for n in pairs(BUILTIN) do set[n] = true end
  for _, k in ipairs(isekur.store_keys()) do
    local n = k:match("^s%.([^.]+)%.")
    if n then set[n] = true end
  end
  for n in pairs(set) do out[#out + 1] = n end
  table.sort(out)
  return out
end

-- {key} filled in: lit's values as they are (a nick may have braces), the slapper's own expanded again
local function expand(s, vars, lit, depth)
  return (s:gsub("{([^{}]*)}", function(k)
    if lit[k] then return lit[k] end
    if not vars[k] then error("no value for {" .. k .. "}", 0) end
    if depth >= 8 then error("{" .. k .. "} goes round in circles", 0) end
    return expand(vars[k], vars, lit, depth + 1)
  end))
end

local sent = {}  -- "network nick" -> when you last slapped them: no slapping back for a while
local function who(srv, nick) return srv .. " " .. nick:lower() end

-- returns what went wrong, if anything; nothing is sent unless every line comes out right
local function slap(srv, target, name, targets, optionals, defs, test)
  local c = config(name)
  if not c then return "No slapper " .. name .. " (/slap -l lists them)" end
  local usages = (tonumber(isekur.store_get("n." .. name .. ".usages")) or 0) + 1
  local total = (tonumber(isekur.store_get("n." .. name .. ".targets")) or 0) + #targets
  local lit = {nick = (srv and isekur.me(srv)) or "you", ["count usages"] = tostring(usages),
               ["count targets"] = tostring(total), ["random fish"] = FISH[math.random(#FISH)]}
  for k, v in pairs(defs or {}) do c[k] = v end
  local ok, lines = pcall(function()
    local list = {}
    for i, t in ipairs(targets) do
      lit.target = t
      list[i] = expand(c.format or "{target}", c, lit, 0)
    end
    lit.target = nil
    local last = table.remove(list)
    lit.targets = #list == 0 and last or table.concat(list, ", ") .. " " .. (c["and"] or "and") .. " " .. last
    local keys = {}
    for k in pairs(c) do
      if k:sub(1, 8) == "command." then keys[#keys + 1] = k end
    end
    if #keys == 0 then error(name .. " has no command: /slap -e " .. name .. " command.default me slaps {targets}", 0) end
    table.sort(keys)
    for _, o in ipairs(optionals or {}) do
      if not c["optional." .. o] then error(name .. " has no optional " .. o, 0) end
      keys[#keys + 1] = "optional." .. o
    end
    local out = {}
    for i, k in ipairs(keys) do
      out[i] = expand(c[k], c, lit, 0)
      if not out[i]:match("^me %S") and not out[i]:match("^say %S") then error(k .. " must start with me or say", 0) end
    end
    return out
  end)
  if not ok then return lines end
  if test then
    for _, l in ipairs(lines) do isekur.print(srv, target, l) end
    return
  end
  isekur.store_set("n." .. name .. ".usages", usages)
  isekur.store_set("n." .. name .. ".targets", total)
  for _, t in ipairs(targets) do sent[who(srv, t)] = isekur.time() end
  for _, l in ipairs(lines) do
    local verb, text = l:match("^(%a+) (.*)")
    if verb == "me" then isekur.exec(srv, target, "/me " .. text)
    else isekur.exec(srv, target, (text:sub(1, 1) == "/" and "/" or "") .. text) end  -- "//x" says "/x": never a command
  end
end

local function words(s)
  local out, i = {}, 1
  while true do
    i = s:find("%S", i)
    if not i then return out end
    local w, e = s:match('^"([^"]*)"()', i)
    if not w then w, e = s:match("^(%S+)()", i) end
    out[#out + 1], i = w, e
  end
end

local function edit(args, say)
  local name, key, value = args:match("^%-e%s+(%S+)%s*(%S*)%s*(.-)%s*$")
  if not name or not name:match("^[%w_-]+$") then return "Usage: /slap -e slapper [key [value]] (the name: letters, digits, _ and -)" end
  local prefix = "s." .. name .. "."
  if key == "" then
    local n = 0
    for _, k in ipairs(isekur.store_keys()) do
      if k:sub(1, #prefix) == prefix then isekur.store_set(k, nil); n = n + 1 end
    end
    if n == 0 then return "Nothing of yours in " .. name end
    return say(BUILTIN[name] and name .. " is as it came" or "Removed " .. name)
  end
  if not key:match("^[%w_.-]+$") then return "A key takes letters, digits, _ . and -" end
  if value == "" then
    if not isekur.store_get(prefix .. key) then return "You haven't set " .. key .. " in " .. name end
    isekur.store_set(prefix .. key, nil)
    return say(name .. ": removed " .. key)
  end
  if (key:match("^command%.") or key:match("^optional%.")) and not value:match("^me %S") and not value:match("^say %S") then
    return "A command starts with me or say"
  end
  isekur.store_set(prefix .. key, value)
  say(name .. ": " .. key .. " = " .. value)
end

local function command(args, srv, target)
  local function say(text) isekur.print(srv, target, text) end
  if args:match("^%-e%f[%s%z]") then return edit(args, say) end
  local w, i = words(args), 1
  local name, pool, random, test, optionals, defs = nil, nil, false, false, {}, {}
  while w[i] and w[i]:sub(1, 1) == "-" do
    local o, a = w[i], w[i + 1]
    i = i + 1
    if o == "--" then break
    elseif o == "-r" then random = true
    elseif o == "-t" then test = true
    elseif o == "-h" then
      for _, l in ipairs(HELP) do say(l) end
      return
    elseif o == "-l" then return say("Slappers: " .. table.concat(names(), ", "))
    elseif (o == "-s" or o == "-c" or o == "-o" or o == "-p") and a then
      i = i + 1
      if o == "-s" then name = a
      elseif o == "-o" then optionals[#optionals + 1] = a
      elseif o == "-c" then
        pool = {}
        for n in a:gmatch("[^,]+") do pool[#pool + 1] = n end
      else
        local c = config(a)
        if not c then return "No slapper " .. a end
        local keys = {}
        for k in pairs(c) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do say(a .. ": " .. k .. " = " .. c[k]) end
        return
      end
    elseif o == "-d" and a and w[i + 1] then
      defs[a], i = w[i + 1], i + 2
    else return "/slap: " .. o .. " is unknown or misses its value (/slap -h)" end
  end
  local targets = {}
  for j = i, #w do
    local t = w[j]:gsub("[,:]+$", "")
    if t ~= "" then targets[#targets + 1] = t end
  end
  if #targets == 0 then return "Usage: /slap nick ... (/slap -h for the options)" end
  if not test and (not srv or not isekur.me(srv)) then return "Slap in a channel or a query, while connected" end
  if random or (pool and #pool > 0) then
    pool = pool and #pool > 0 and pool or names()
    name = pool[math.random(#pool)]
  end
  return slap(srv, target, name or isekur.opt("slapper", srv, target), targets, optionals, defs, test)
end

isekur.command("slap", "nick ... | -h for the options", function(args, srv, target)
  local err = command(args, srv, target)
  if err then isekur.print(srv, target, err) end  -- where you typed it (a returned string shows in the console)
end)

-- the nicks an action "slaps a, b and c ..." hits, lowercase
local function hit(text)
  text = text:gsub("\3%d?%d?,?%d?%d?", ""):gsub("[\2\15\17\22\29\30\31]", ""):lower()
  local w, out = words(text), {}
  if w[1] ~= "slaps" then return out end
  local i = 2
  while w[i] do
    out[#out + 1] = w[i]:gsub("[,.!:;]+$", "")
    if w[i]:sub(-1) == "," then i = i + (w[i + 1] == "and" and 2 or 1)
    elseif w[i + 1] == "and" or w[i + 1] == "&" then i = i + 2
    else break end
  end
  return out
end

-- Slapping back must never loop with someone else's auto slap: nobody you slapped in the last COOL seconds (by
-- hand or automatically) is slapped back, so an answer to yours ends there; and one automatic slap per network
-- every GAP seconds, whatever nicks they come from.
local COOL, GAP = 600, 30
local last_auto, queue = {}, {}

isekur.on("message", function(e)
  if not e.action or e.notice or not isekur.is_chan(e.srv, e.target) then return end
  local me = isekur.me(e.srv)
  if not me then return end
  if e.self then  -- a /me slaps you typed (here or in another client)
    for _, t in ipairs(hit(e.text)) do sent[who(e.srv, t)] = isekur.time() end
    return
  end
  if not isekur.opt("slapback", e.srv, e.target) or isekur.away(e.srv) or not isekur.attached() then return end
  local mine = false
  for _, t in ipairs(hit(e.text)) do mine = mine or t == me:lower() end
  local now, key = isekur.time(), who(e.srv, e.nick)
  if not mine or now - (sent[key] or -COOL) < COOL or now - (last_auto[e.srv] or -GAP) < GAP then return end
  sent[key], last_auto[e.srv] = now, now
  queue[#queue + 1] = {e.srv, e.target, e.nick}
end)

-- sent a moment later, so it shows after their line
isekur.on("tick", function()
  local q = queue
  queue = {}
  for _, s in ipairs(q) do
    if isekur.me(s[1]) then
      local err = slap(s[1], s[2], isekur.opt("slapper", s[1], s[2]), {s[3]})
      if err then isekur.print(s[1], s[2], err) end
    end
  end
end)

isekur.on("nickmenu", function(e) return {{"Slap", "/slap " .. e.nick}} end)
