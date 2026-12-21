-- version: 1.1
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- popup: a popup when someone mentions you, replies to you or writes to you in private: your desktop's own notification
-- (`desktop`, on), a box inside iSekur (`box`, off), or both. Not for the tab you're using at that moment (`here` on: also).
-- Most terminals show no notification while their own window has the focus: /popup test waits 5 seconds, to switch to another. A channel or network without them: /plugin disable popup net/#chan
isekur.setting("desktop", true, "g", "your desktop's notification, sent through the terminal you're attached from")
isekur.setting("box", false, "g", "a box inside iSekur, in the terminal and the webchat: a click on it goes to the tab")
isekur.setting("secs", 8, "g", "seconds the box stays (1 to 60)")
isekur.setting("private", true, "n", "private messages too (off: only what mentions you)")
isekur.setting("notices", true, "n", "notices that mention you too")
isekur.setting("here", false, "g", "also for the tab you're in, while you're using iSekur")
isekur.setting("max", 10, "g", "popups a minute at most (the rest are dropped)")

local shown, minute = 0, 0

local function popup(t)
  t.desktop, t.box, t.secs = isekur.opt("desktop"), isekur.opt("box"), isekur.opt("secs")
  return isekur.popup(t)
end

-- ponytail: "using it" is a key, click or mouse move in the last 30 seconds; the terminal's focus reports would be exact
local function looking(srv, target)
  local s, name = isekur.active()
  return s == srv and target and name:lower() == target:lower() and isekur.inactive() < 30
end

isekur.on("highlight", function(e)
  if e.private and not isekur.opt("private", e.srv) then return end
  if e.notice and not isekur.opt("notices", e.srv) then return end
  if not isekur.opt("here") and looking(e.srv, e.target) then return end
  local m = isekur.time() // 60
  if m ~= minute then minute, shown = m, 0 end
  if shown >= isekur.opt("max") then return end
  local where = e.target and not e.private and " in " .. e.target or ""
  local title = e.nick == "" and e.srv or e.nick .. where .. " (" .. e.srv .. ")"
  if popup{title = title, text = (e.action and "* " .. e.nick .. " " or "") .. e.text, srv = e.srv, target = e.target} then
    shown = shown + 1
  end  -- nothing returned: highmon and the CMD tab still get it
end)

local test_at  -- when /popup test's desktop one goes out
isekur.command("popup", "test", function(args, srv, target)
  if args ~= "test" then return "Usage: /popup test (its settings: /plugin set popup)" end
  if not isekur.opt("desktop") and not isekur.opt("box") then return "desktop and box are both off: /plugin set popup desktop on" end
  local box = isekur.opt("box") and isekur.popup{title = "iSekur", text = "popup works", srv = srv, target = target, desktop = false, box = true, secs = isekur.opt("secs")}
  if isekur.opt("desktop") and isekur.attached() then
    test_at = isekur.time() + 5
    isekur.print(srv, target, "popup: the desktop's comes in 5 seconds: switch to another window now, most terminals show none while they have the focus", true)
  elseif not box then
    return "nowhere to show it: the desktop's needs a terminal attached (the webchat has its own, the bell button)"
  end
end)

isekur.on("tick", function()
  if test_at and isekur.time() >= test_at then
    test_at = nil
    isekur.popup{title = "iSekur", text = "popup works"}
  end
end)
