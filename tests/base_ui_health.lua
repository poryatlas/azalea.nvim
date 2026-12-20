return function(lines, disabled)
  local report = table.concat(lines, "\n")
  assert(report:find("azalea", 1, true), "missing azalea health section")
  local required = { "devon.nvim", "mini.input", "fzf-lua vim.ui.select", "devon table", "devon status" }
  local ready = {}
  for _, line in ipairs(lines) do
    assert(not line:match("^%s*%-[^%w]*ERROR%s+"), report)
    assert(not line:match("^%s*%-[^%w]*WARNING%s+Base UI:"), report)
    for _, component in ipairs(required) do
      local rest = line:match("^%s*%-[^%w]*OK%s+Base UI:%s+" .. vim.pesc(component) .. "(.*)$")
      if rest and not rest:match("^[%w_%-%.]") then
        if component == "devon.nvim" then
          assert(rest:find("api_level", 1, true), line)
        end
        assert(component ~= disabled, line)
        ready[component] = true
      elseif
        component == disabled
        and line:match("^%s*%-[^%w]*INFO Base UI: " .. vim.pesc(component) .. " %(disabled by host options%)$")
      then
        ready[component] = true
      end
    end
  end
  for _, component in ipairs(required) do
    assert(ready[component], "missing Base UI result for " .. component .. "\n" .. report)
  end
end
