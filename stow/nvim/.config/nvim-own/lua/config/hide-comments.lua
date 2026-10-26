-- Toggle hiding of comments in all treesitter-highlighted buffers.
-- Whole-line comments are removed from the display entirely (conceal_lines),
-- trailing comments are concealed inline. j/k and the arrow keys skip hidden lines; other jumps
-- (search, G, ...) can still land on one, which then reveals it.

local ns = vim.api.nvim_create_namespace 'hide-comments'
local enabled = false
-- buf -> set of hidden (1-based) line numbers, for j/k to skip
local hidden = {}

-- the range of a comment node, with a trailing newline (end_col 0 on the next row) folded back
local function node_range(node)
  local sr, sc, er, ec = node:range()
  if ec == 0 and er > sr then
    return sr, sc, er - 1, -1
  end
  return sr, sc, er, ec
end

local function hide(buf, sr, sc, er, ec)
  local first = vim.api.nvim_buf_get_lines(buf, sr, sr + 1, false)[1] or ''
  local last = vim.api.nvim_buf_get_lines(buf, er, er + 1, false)[1] or ''
  local before = first:sub(1, sc)
  local after = ec == -1 and '' or last:sub(ec + 1)

  if before:match '^%s*$' and after:match '^%s*$' then
    vim.api.nvim_buf_set_extmark(buf, ns, sr, 0, { end_row = er, conceal_lines = '' })
    for row = sr + 1, er + 1 do
      hidden[buf][row] = true
    end
  elseif after:match '^%s*$' then
    -- trailing comment: also swallow the whitespace between code and comment
    local start = #before:match '^(.-)%s*$'
    vim.api.nvim_buf_set_extmark(buf, ns, sr, start, { end_row = er, end_col = ec == -1 and #last or ec, conceal = '' })
  end
end

local function apply(buf)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  hidden[buf] = {}
  if not enabled then
    return
  end

  local parser = vim.treesitter.get_parser(buf, nil, { error = false })
  if not parser then
    return
  end
  parser:parse(true)

  parser:for_each_tree(function(tree, ltree)
    local query = vim.treesitter.query.get(ltree:lang(), 'highlights')
    if not query then
      return
    end
    for id, node in query:iter_captures(tree:root(), buf) do
      if query.captures[id]:match '^comment' then
        hide(buf, node_range(node))
      end
    end
  end)
end

local function set_conceallevel(win)
  if enabled and vim.wo[win].conceallevel == 0 then
    vim.w[win].hide_comments_prev_cl = 0
    vim.wo[win].conceallevel = 2
  elseif not enabled and vim.w[win].hide_comments_prev_cl then
    vim.wo[win].conceallevel = vim.w[win].hide_comments_prev_cl
    vim.w[win].hide_comments_prev_cl = nil
  end
end

vim.api.nvim_create_autocmd({ 'BufWinEnter', 'TextChanged', 'InsertLeave' }, {
  group = vim.api.nvim_create_augroup('hide-comments', { clear = true }),
  callback = function(args)
    if enabled then
      apply(args.buf)
      set_conceallevel(vim.api.nvim_get_current_win())
    end
  end,
})

-- j/k that step over hidden lines, keeping counts and visual mode intact
local function step(key, dir)
  return function()
    local rows = hidden[vim.api.nvim_get_current_buf()]
    local count = vim.v.count1
    if not enabled or not rows or next(rows) == nil then
      return vim.cmd.normal { count .. key, bang = true }
    end
    local line, last = vim.fn.line '.', vim.fn.line '$'
    local target = line
    for _ = 1, count do
      local next_line = target + dir
      while rows[next_line] do
        next_line = next_line + dir
      end
      if next_line < 1 or next_line > last then
        break
      end
      target = next_line
    end
    if target ~= line then
      vim.cmd.normal { math.abs(target - line) .. key, bang = true }
    end
  end
end

for _, key in ipairs { 'j', '<Down>' } do
  vim.keymap.set({ 'n', 'x' }, key, step('j', 1), { desc = 'Down, skipping hidden comments' })
end
for _, key in ipairs { 'k', '<Up>' } do
  vim.keymap.set({ 'n', 'x' }, key, step('k', -1), { desc = 'Up, skipping hidden comments' })
end

vim.keymap.set('n', '<leader>tc', function()
  enabled = not enabled
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    set_conceallevel(win)
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      apply(buf)
    end
  end
  vim.notify('Comments ' .. (enabled and 'hidden' or 'shown'))
end, { desc = '[T]oggle [C]omments' })
