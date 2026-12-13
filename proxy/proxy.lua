-- version: 1.1
-- author: Gerardo Canosa
-- contact: gera.canosa@gmail.com
-- proxy: connect a network through a SOCKS4/SOCKS5 or HTTP proxy, or an SSH jump host, the others stay direct.
-- Set the url on the networks that need it:
--   /plugin set proxy@sekurnet url socks5://127.0.0.1:9050        (Tor: the proxy resolves the names)
--   /plugin set proxy@work url http://me@proxy.lan:3128
--   /plugin set proxy@work password secret                       (hidden on screen, encrypted in the config)
--   /plugin set proxy@other url ssh://me@jump.example.org:22       (ssh -W: keys or an agent, no password prompt)
-- A url set without @network applies to every network that has none of its own.
-- Then /reconnect there. With a url that can't be used the network doesn't connect. But if the plugin is off, removed
-- or not loaded (isekur --safe), connections go direct.
-- Only the IRC connection goes through it: DCC, link previews and other plugins' downloads go direct.
isekur.setting("url", "", "n", "socks5://[user@]host[:1080], socks4://, http://[user@]host[:8080], ssh://[user@]host[:22]; empty: direct")
isekur.setting("password", "", "n", "the password of the url's user (socks5 and http)")

isekur.on("connect", function(e)
  local url, pw = isekur.opt("url", e.srv), isekur.opt("password", e.srv)
  if url == "" then return end
  if pw ~= "" and not url:lower():find("^ssh:") then  -- user@ with no password of its own
    url = url:gsub("^(%w+://[^:@]+)@", function(u) return u .. ":" .. pw .. "@" end)
  end
  local ok, err = pcall(isekur.proxy, e.srv, url)
  if not ok then  -- iSekur 0.6.1 and older: an error here would connect direct, so a proxy nobody answers at
    print(e.srv .. ": not connecting: " .. tostring(err))
    isekur.proxy(e.srv, "socks5://127.0.0.1:1")
  end
end)
