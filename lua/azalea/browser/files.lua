local M = {}

-- Load one level at a time. Devon discards replies to collapsed branches.
function M.scan(path, state, done)
  vim.uv.fs_scandir(
    path,
    vim.schedule_wrap(function(err, req)
      if state.closed then
        return
      end
      if err then
        return done(nil, err)
      end
      local nodes = {}
      while true do
        local name, kind = vim.uv.fs_scandir_next(req)
        if not name then
          break
        end
        local dir = kind == "directory"
        local id = vim.fs.joinpath(path, name)
        table.insert(nodes, {
          id = id,
          label = vim.fn.strtrans(name) .. (dir and "/" or ""),
          has_children = dir,
          expanded = state.memory.open[id] == true,
          hl = dir and "Directory" or nil,
        })
      end
      table.sort(nodes, function(a, b)
        if a.has_children ~= b.has_children then
          return a.has_children
        end
        return a.id < b.id
      end)
      done(nodes)
    end)
  )
end

return M
