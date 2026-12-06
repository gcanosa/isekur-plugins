-- version: 1.0
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- sysinfo: /sysinfo shows this machine on one line: host, system, CPU, uptime, load, memory, disk, battery.
-- /sysinfo cpu memory shows only those; /sysinfo -say sends the line to the channel or query you're in.
-- Inspired by weechat's sysinfo script, written from scratch.
isekur.setting("parts", "host os cpu uptime load memory disk battery", "g",
  "what /sysinfo shows, in this order: host os cpu uptime load memory disk battery")
isekur.setting("separator", " | ", "g", "between the parts")

local function size(n)  -- 1536 -> "1.5 KB"
  local u, i = {"B", "KB", "MB", "GB", "TB"}, 1
  while n >= 1024 and i < #u do n, i = n / 1024, i + 1 end
  return (i <= 2 and "%d %s" or "%.1f %s"):format(n, u[i])
end

local function dur(s)  -- 3d 4h 22m, seconds below a minute
  local d, h, m = s // 86400, s % 86400 // 3600, s % 3600 // 60
  if d > 0 then return ("%dd %dh %dm"):format(d, h, m) end
  if h > 0 then return ("%dh %dm"):format(h, m) end
  return m > 0 and ("%dm"):format(m) or ("%ds"):format(s)
end

local function pct(used, total) return total > 0 and ("%d%%"):format(used * 100 // total) or "?" end

-- each part: a function from isekur.sysinfo()'s table to its text, nil when there's nothing to say
local parts = {
  host = function(s) return s.host and "Host: " .. s.host end,
  os = function(s)
    if not s.os then return nil end
    local kernel = s.os .. (s.kernel and " " .. s.kernel or "") .. (s.arch and "/" .. s.arch or "")
    return "OS: " .. (s.distro and s.distro .. " (" .. kernel .. ")" or kernel)
  end,
  cpu = function(s)
    if not s.cpu then return nil end
    local c = s.cpu:gsub("%(R%)", ""):gsub("%(TM%)", ""):gsub("%(tm%)", ""):gsub("@ *[%d.]+ *GHz", "")
                   :gsub(" CPU", ""):gsub(" Processor", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return "CPU: " .. ((s.cores or 0) > 1 and s.cores .. " x " or "") .. c
  end,
  uptime = function(s) return s.uptime and "Uptime: " .. dur(s.uptime) end,
  load = function(s) return s.load and ("Load: %.2f %.2f %.2f"):format(s.load[1], s.load[2], s.load[3]) end,
  memory = function(s)
    if not s.mem_total then return nil end
    local used = s.mem_total - s.mem_free
    return ("Memory: %s / %s (%s)"):format(size(used), size(s.mem_total), pct(used, s.mem_total))
  end,
  disk = function(s)
    if not s.disk_total then return nil end
    local used = s.disk_total - (s.disk_free or 0)
    return ("Disk: %s / %s (%s)"):format(size(used), size(s.disk_total), pct(used, s.disk_total))
  end,
  battery = function(s) return s.battery and ("Battery: %d%%"):format(s.battery) end,
}

isekur.command("sysinfo", "[host|os|cpu|uptime|load|memory|disk|battery ...] [-say]", function(args, srv, target)
  local say, want = false, {}
  for w in args:lower():gmatch("%S+") do
    if w == "-say" then say = true
    elseif parts[w] then want[#want + 1] = w
    else return "sysinfo: unknown part '" .. w .. "' (host os cpu uptime load memory disk battery, or -say)" end
  end
  if #want == 0 then
    for w in isekur.opt("parts"):lower():gmatch("%S+") do if parts[w] then want[#want + 1] = w end end
  end
  local s, out = isekur.sysinfo(), {}
  for _, w in ipairs(want) do out[#out + 1] = parts[w](s) end
  if #out == 0 then return "sysinfo: nothing to show" end
  local line = table.concat(out, isekur.opt("separator"))
  if not say then isekur.print(srv, target, line, true); return end
  if not srv or not target then return "sysinfo: -say needs a channel or a query" end
  isekur.say(srv, target, line)
end)
