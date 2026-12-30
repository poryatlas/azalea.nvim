local M = {}
local fn = vim.fn
local active

function M.open(choose, roots, remove)
  if active then
    return active:focus("projects")
  end
  local devon = require("devon")
  local filter = ""
  if not roots[1] then
    return vim.notify("No recent projects")
  end
  local tree = devon.tree.new()
  local layout
  local function render(query)
    local rows = {}
    for _, path in ipairs(roots) do
      if path:lower():find(query:lower(), 1, true) then
        local label = vim.fs.basename(path) .. "  " .. fn.fnamemodify(path, ":~")
        rows[#rows + 1] = { id = path, label = fn.strtrans(label) }
      end
    end
    tree:render(rows)
    tree:set_state(#rows > 0 and "ready" or "empty", "No matching projects")
  end
  local function select(ctx, restore)
    if ctx.id then
      layout:destroy()
      choose(ctx.id, restore)
    end
  end
  local actions = {
    {
      key = "<CR>",
      desc = "Open project",
      fn = function(ctx)
        select(ctx, false)
      end,
    },
    {
      key = "s",
      desc = "Restore latest session",
      fn = function(ctx)
        select(ctx, true)
      end,
    },
    {
      key = "d",
      desc = "Remove from history",
      fn = function(ctx)
        if ctx.id then
          roots = remove(ctx.id)
          render(filter)
        end
      end,
    },
    {
      key = "f",
      desc = "Filter projects",
      fn = function()
        devon.prompt({
          title = "Filter projects",
          client = "azalea-recent",
          pane = layout:pane("projects"),
          default = filter,
          on_change = render,
        }, function(value)
          filter = value or filter
          render(filter)
        end)
      end,
    },
  }
  layout = devon.layout.new({
    client = "azalea-recent",
    title = "Recent Projects",
    close_keys = { "q", "<Esc>" },
    on_close = function()
      active = nil
      layout:destroy()
    end,
    width = { ratio = 0.8, max = 100 },
    height = { ratio = 0.6, max = 18 },
    panes = { { name = "projects", filetype = "azalea_projects", widget = tree, actions = actions } },
  })
  render(filter)
  if not layout:open() then
    layout:destroy()
    return vim.notify("Not enough room for recent projects", vim.log.levels.WARN)
  end
  active = layout
  layout:pane("projects"):set_chrome("right", devon.actions.hints(actions))
end

return M
