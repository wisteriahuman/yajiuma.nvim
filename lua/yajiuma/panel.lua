local M = {}
local api = vim.api

local win, buf

M.cfg = { width = 36, max_lines = 300 }

local function valid()
  return win and api.nvim_win_is_valid(win)
end

function M.open()
  if valid() then return end
  buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].filetype = 'yajiuma'

  local cur = api.nvim_get_current_win()
  vim.cmd('botright vsplit')
  win = api.nvim_get_current_win()
  api.nvim_win_set_buf(win, buf)
  pcall(api.nvim_win_set_width, win, M.cfg.width)

  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].wrap = true
  vim.wo[win].winfixwidth = true
  vim.wo[win].cursorline = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].statusline = ' 野次馬コメント '
  vim.bo[buf].modifiable = false

  pcall(api.nvim_set_current_win, cur)
end

function M.add(text)
  if not valid() then M.open() end
  vim.bo[buf].modifiable = true

  local n = api.nvim_buf_line_count(buf)
  local first = api.nvim_buf_get_lines(buf, 0, 1, false)[1]
  if n == 1 and (first == nil or first == '') then
    api.nvim_buf_set_lines(buf, 0, 1, false, { '> ' .. text })
  else
    api.nvim_buf_set_lines(buf, n, n, false, { '> ' .. text })
  end

  local total = api.nvim_buf_line_count(buf)
  if total > M.cfg.max_lines then
    api.nvim_buf_set_lines(buf, 0, total - M.cfg.max_lines, false, {})
  end

  vim.bo[buf].modifiable = false

  if valid() then
    local last = api.nvim_buf_line_count(buf)
    pcall(api.nvim_win_set_cursor, win, { last, 0 })
  end
end

function M.close()
  if valid() then pcall(api.nvim_win_close, win, true) end
  win, buf = nil, nil
end

return M
