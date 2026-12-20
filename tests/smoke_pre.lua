-- --cmd runs before init.lua. Opening an idle handle is harmless.
_G.__azalea_smoke_pre_ran = true
_G.__azalea_net_attempts = {}

local function observe(methods, name, prefix)
  local original = methods[name]
  if type(original) == "function" then
    methods[name] = function(...)
      table.insert(_G.__azalea_net_attempts, prefix .. name)
      return original(...)
    end
  end
end

for _, name in ipairs({ "tcp_connect", "udp_connect", "udp_send", "udp_try_send", "getaddrinfo", "getnameinfo" }) do
  observe(vim.uv, name, "")
end

-- Luv also exposes these operations through shared userdata metatables.
for kind, names in pairs({ tcp = { "connect" }, udp = { "connect", "send", "try_send" } }) do
  local handle = assert(vim.uv["new_" .. kind]())
  local methods = getmetatable(handle).__index
  handle:close()
  for _, name in ipairs(names) do
    observe(methods, name, kind .. ":")
  end
end
