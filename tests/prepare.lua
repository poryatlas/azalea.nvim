-- Explicit online CI preparation only. No offline runner calls this script.
local cache = assert(vim.env.AZALEA_PLUGIN_CACHE)
local root = assert(vim.uv.cwd())
local parent = assert(vim.uv.fs_realpath(vim.fs.dirname(cache)))
assert(cache:sub(1, 1) == "/" and parent ~= root and not vim.startswith(parent, root .. "/"))
assert(vim.uv.fs_mkdir(cache, 448)) -- require a new, private cache

for _, plugin in ipairs(dofile("lua/azalea/plugin_manifest.lua")) do
  if plugin.tier == "core" and plugin.release == "v0.1" then
    assert(plugin.name:match("^[%w._-]+$") and plugin.name ~= "." and plugin.name ~= "..")
    assert(plugin.repo:match("^[%w._-]+/[%w._-]+$"))
    local repo = "https://github.com/" .. plugin.repo .. ".git"
    local target = cache .. "/" .. plugin.name .. ".git"
    local result = vim.system({ vim.env.GIT_BIN or "git", "clone", "--mirror", repo, target }):wait()
    assert(result.code == 0, plugin.name .. ": " .. result.stderr)
  end
end
