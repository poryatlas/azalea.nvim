-- Only one source runs at a time. Hosts without a matching parser/query
-- still get a usable outline if their server supports documentSymbol.
local api, ts = vim.api, vim.treesitter
local method = "textDocument/documentSymbol"
local M = {}

local c = [[
  [(function_definition) (declaration) (field_declaration)] @Function
  (struct_specifier) @Struct
  (enum_specifier) @Enum
  (union_specifier) @Struct
  (enumerator) @EnumMember
  (type_definition) @TypeAlias
]]
local queries = {
  c = c,
  cpp = c .. [[
    (namespace_definition) @Namespace
    (alias_declaration) @TypeAlias
    (class_specifier) @Class
  ]],
  lua = "(function_declaration) @Function",
  python = "(class_definition) @Class (function_definition) @Function",
  rust = "(struct_item) @Struct (enum_item) @Enum (function_item) @Function (trait_item) @Interface",
}

local function title(node, kind, buf, decl)
  local name
  if decl then
    while decl do
      local t = decl:type()
      if t == "qualified_identifier" then
        -- In a pointer to member the pointer operator is part of T::*name.
        local inner = decl
        while inner and inner:type() == "qualified_identifier" do
          inner = inner:field("name")[1]
        end
        if inner and inner:type() == "pointer_type_declarator" then
          decl, t = inner, "pointer_declarator"
        end
      end
      if t == "function_declarator" then
        name = decl
        -- The operator nearest the identifier distinguishes (*cb)(int)
        -- from (*factory())(int). Only the latter declares a function.
      elseif t == "pointer_declarator" or t == "reference_declarator" or t == "array_declarator" then
        name = nil
      elseif t == "identifier" or t == "field_identifier" or t == "type_identifier" or t == "qualified_identifier" then
        if not name and kind ~= "TypeAlias" then
          kind = node:type() == "field_declaration" and "Field" or "Variable"
        end
        name = name or decl
        break
      end
      if t == "parenthesized_declarator" and decl:named_child_count() > 1 then
        -- The pinned C++ grammar can report T:: as an ERROR before a field pointer.
        decl = decl:named_child(decl:named_child_count() - 1)
      else
        decl = decl:field("declarator")[1] or decl:named_child(0)
      end
    end
  end
  name = name or node:field("name")[1]
  if name then
    local row, col, start = name:start()
    local _, _, stop = name:end_()
    if stop - start > 512 then
      local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
      return vim.fn.strcharpart(line:sub(col + 1, col + 512), 0, 120) .. "…", row + 1, col, kind
    end
    local label = ts.get_node_text(name, buf):gsub("%s+", " ")
    return label, row + 1, col, kind
  elseif kind == "Namespace" then
    local row, col = node:start()
    return "(anonymous)", row + 1, col, kind
  end
end

local function add(parent, label, row, col, start, finish, kind)
  -- Include sibling ordinal only for repeated signatures, not source rows.
  local base = parent.id .. "/" .. #label .. ":" .. label
  parent.counts = parent.counts or {}
  local n = (parent.counts[base] or 0) + 1
  parent.counts[base] = n
  local node = {
    id = base .. ":" .. n,
    label = label,
    expanded = true,
    children = {},
    data = { row = row, col = col, first = start, last = finish, kind = kind, parent = parent.id },
  }
  table.insert(parent.children, node)
  return node
end

-- Checking bodies here avoids expensive C++ grammar analysis when compiling
-- field constraints. title() still requires a name for each of these types.
local definitions = { struct_specifier = true, union_specifier = true, enum_specifier = true, class_specifier = true }

local function collect(query, root, buf)
  local top = { id = "", children = {} }
  local stack = { top }
  for id, node in query:iter_captures(root, buf) do
    local first, _, start_byte, last, end_col, stop = node:range(true)
    while #stack > 1 and stack[#stack].stop <= start_byte do
      table.remove(stack)
    end
    local parent = stack[#stack]
    -- Omit function-local declarations even in the full view. Several fields
    -- may share one declaration (int x, y), so collect each declarator.
    local t = node:type()
    if (parent.kind ~= "Function" or t ~= "declaration") and (not definitions[t] or node:field("body")[1]) then
      local capture = query.captures[id]
      local declarations = node:field("declarator")
      local item
      for i = 1, math.max(1, #declarations) do
        local label, row, col, kind = title(node, capture, buf, declarations[i])
        if label then
          item = add(parent, label, row, col, first + 1, last + (end_col > 0 and 1 or 0), kind)
        end
      end
      if item then
        table.insert(stack, { id = item.id, children = item.children, stop = stop, kind = item.data.kind })
      end
    end
  end
  return top.children
end

local function from_lsp(buf, symbols, encoding, parent)
  local group = { id = parent, children = {} }
  for _, symbol in ipairs(symbols) do
    local range = symbol.range or symbol.location.range
    local pos = (symbol.selectionRange or range).start
    local line = api.nvim_buf_get_lines(buf, pos.line, pos.line + 1, false)[1] or ""
    local col = vim.str_byteindex(line, encoding, pos.character, false)
    local last = range["end"]
    local node = add(
      group,
      symbol.name,
      pos.line + 1,
      col,
      range.start.line + 1,
      last.line + (last.character > 0 and 1 or 0),
      vim.lsp.protocol.SymbolKind[symbol.kind] or "Object"
    )
    if symbol.children then
      node.children = from_lsp(buf, symbol.children, encoding, node.id)
    end
  end
  table.sort(group.children, function(a, b)
    return a.data.first < b.data.first or a.data.first == b.data.first and a.data.col < b.data.col
  end)
  return group.children
end

-- Filtering never changes provider data, stable IDs or the cached branch
-- state. A matching descendant can still be shown under a hidden parent.
local compact = {
  "Namespace",
  "Class",
  "Struct",
  "Enum",
  "Interface",
  "Function",
  "Method",
  "Constructor",
  "Module",
  "Package",
  "Operator",
}
function M.filter(all, kinds)
  local wanted = {}
  for _, kind in ipairs(kinds or compact) do
    wanted[kind] = true
  end
  local function project(nodes, out)
    for _, item in ipairs(nodes) do
      if wanted[item.data.kind] then
        local visible = { id = item.id, label = item.label, expanded = item.expanded, data = item.data, children = {} }
        out[#out + 1] = visible
        project(item.children, visible.children)
      else
        project(item.children, out)
      end
    end
    return out
  end
  return project(all, {})
end

function M.read(buf, preferred, done)
  local cancelled, client, request_id
  local index = 0
  local sources = preferred == "lsp" and { "lsp", "treesitter" } or { "treesitter", "lsp" }
  local function active()
    return not cancelled and api.nvim_buf_is_loaded(buf)
  end
  local function attempt(nodes)
    if not active() then
      return
    end
    index = index + 1
    if nodes and #nodes > 0 or index > #sources then
      return done(nodes or {}, sources[index - 1])
    end
    if sources[index] == "treesitter" then
      local lang = ts.language.get_lang(vim.bo[buf].filetype)
      if not queries[lang] then
        return attempt()
      end
      local ok, parser = pcall(ts.get_parser, buf, lang)
      local parsed, query = pcall(ts.query.parse, lang, queries[lang])
      if not (ok and parser and parsed) then
        return attempt()
      end
      parser:parse(false, function(_, trees)
        if active() then
          attempt(trees and trees[1] and collect(query, trees[1]:root(), buf))
        end
      end)
    else
      client = vim.lsp.get_clients({ bufnr = buf, method = method })[1]
      if not client then
        return attempt()
      end
      local params = { textDocument = vim.lsp.util.make_text_document_params(buf) }
      local ok, id = client:request(method, params, function(err, result)
        if active() then
          request_id = nil
          attempt(not err and result and from_lsp(buf, result, client.offset_encoding, "") or nil)
        end
      end, buf)
      if not ok then
        return attempt()
      end
      request_id = id
    end
  end
  attempt()
  return function()
    cancelled = true
    if request_id then
      client:cancel_request(request_id)
    end
  end
end

return M
