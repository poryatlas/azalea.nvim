local api, uv = vim.api, vim.uv
local M = {}
local headers = { "h", "hpp", "hh", "hxx", "H" }
local sources = { "cpp", "cc", "c", "cxx", "C" }

local function readable(path)
  local stat = uv.fs_stat(path)
  return stat and stat.type == "file" and vim.fn.filereadable(path) == 1
end

-- Some libraries put one package name below include/ but not below src/.
-- Require evidence from the source itself before dropping or adding that
-- component. Do not walk include/ or read a whole translation unit.
local function includes(source, visit)
  if not readable(source) then
    return
  end
  local fd = uv.fs_open(source, "r", 0)
  if not fd then
    return
  end
  local prefix = uv.fs_read(fd, 8192, 0)
  uv.fs_close(fd)
  for line in (prefix or ""):gmatch("[^\r\n]+") do
    local name = line:match('^%s*#%s*include%s*[<"]([^>"]+)[>"]')
    if name then
      visit(name)
    end
  end
end

-- Probe sibling filenames and the nearest mirrored source/include tree.
-- Paths are literal, even for a checkout containing glob or shell characters.
function M.candidates(file)
  local stem, ext = file:match("^(.*)%.([^./]+)$")
  local is_header = vim.tbl_contains(headers, ext)
  if not is_header and not vim.tbl_contains(sources, ext) then
    return {}
  end
  local stems = { stem }
  local from, to = is_header and "include" or "src", is_header and "src" or "include"
  local parent, tail = stem:match("^(.*)/" .. from .. "/(.+)$")
  if parent then
    stems[2] = parent .. "/" .. to .. "/" .. tail
  end
  local paths, seen = {}, {}
  local function add(path)
    local real = uv.fs_realpath(path)
    if real and not seen[real] and readable(path) then
      paths[#paths + 1] = path
      seen[real] = true
    end
  end
  for _, base in ipairs(stems) do
    for _, suffix in ipairs(is_header and sources or headers) do
      add(base .. "." .. suffix)
    end
  end
  if parent and #paths == 0 then
    if is_header then
      local relative = tail:match("^[^/]+/(.+)$")
      if relative then
        for _, suffix in ipairs(sources) do
          local path = parent .. "/src/" .. relative .. "." .. suffix
          includes(path, function(name)
            if name == tail .. "." .. ext then
              add(path)
            end
          end)
        end
      end
    else
      includes(file, function(name)
        local package_name, relative, suffix = name:match("^([^/]+)/(.+)%.([^./]+)$")
        if relative == tail and package_name ~= ".." and package_name ~= "." and vim.tbl_contains(headers, suffix) then
          add(parent .. "/include/" .. name)
        end
      end)
    end
  end
  return paths
end

local pending
function M.switch()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local file = api.nvim_buf_get_name(buf)
  if vim.bo.buftype ~= "" or file == "" or vim.b.azalea_plain_read then
    return
  end
  if pending then
    pending()
  end
  local tick = api.nvim_buf_get_changedtick(buf)
  local function current()
    return api.nvim_get_current_win() == win
      and api.nvim_get_current_buf() == buf
      and api.nvim_buf_get_name(buf) == file
      and api.nvim_buf_get_changedtick(buf) == tick
  end
  local function jump(path)
    if current() and path and readable(path) then
      vim.cmd.edit({ args = { path }, magic = { file = false } })
    end
  end
  local client = vim.lsp.get_clients({ bufnr = buf, name = "clangd" })[1]
  local timer, request, watch
  local function cancel()
    pending = nil
    if watch then
      api.nvim_del_autocmd(watch)
      watch = nil
    end
    if timer and not timer:is_closing() then
      timer:close()
    end
    if request then
      client:cancel_request(request)
      request = nil
    end
  end
  pending = cancel
  local function finish(uri)
    if pending ~= cancel then
      return
    end
    cancel()
    if not current() then
      return
    end
    if type(uri) == "string" and uri:match("^file:") then
      local path = vim.uri_to_fname(uri)
      if path ~= file and readable(path) then
        return jump(path)
      end
    end
    local paths = M.candidates(file)
    if #paths == 0 then
      vim.notify("No matching C/C++ header or source found. Try <Space>ff.", vim.log.levels.INFO)
    elseif #paths == 1 then
      jump(paths[1])
    else
      require("azalea.relations.view").files(paths, jump)
    end
  end
  if client then
    local sent, id = client:request(
      "textDocument/switchSourceHeader",
      { uri = vim.uri_from_bufnr(buf) },
      function(err, uri)
        request = nil
        finish(not err and uri or nil)
      end,
      buf
    )
    if sent and pending == cancel then
      request = id
      local events = { "InsertEnter", "CmdlineEnter", "BufLeave", "WinLeave", "FileType", "LspDetach" }
      watch = api.nvim_create_autocmd(events, {
        buffer = buf,
        callback = function(event)
          if event.event ~= "LspDetach" or event.data.client_id == client.id then
            cancel()
          end
        end,
      })
      timer = vim.defer_fn(function()
        finish()
      end, 600)
      return
    end
  end
  finish()
end

return M
