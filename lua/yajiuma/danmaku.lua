local M = {}
local uv = vim.uv or vim.loop
local api = vim.api

local active = {}
local queue = {}
local timer = nil
local last_spawn = 0
local next_gap = 0

M.cfg = {
  fps = 30,
  speed_min = 0.5,
  speed_max = 1.1,
  gap = 3,
  row_gap = 1, -- 同じ行の重なりだけ防ぐ（行はランダムでOK）
  -- 弾幕を流すタイミングの最低間隔(ms)。これで横方向にばらけて団子にならない
  launch_gap_ms = 650,
  launch_jitter = 0.5, -- ↑にこの割合のゆらぎを足す（0.5なら 0.5〜1.5倍）
}

local colors = { 'Yajiuma1', 'Yajiuma2', 'Yajiuma3', 'Yajiuma4', 'Yajiuma5', 'Yajiuma6' }

local function ensure_hl()
  local defs = {
    Yajiuma1 = { fg = '#ffffff' }, Yajiuma2 = { fg = '#ffd866' },
    Yajiuma3 = { fg = '#78dce8' }, Yajiuma4 = { fg = '#a9dc76' },
    Yajiuma5 = { fg = '#ff6188' }, Yajiuma6 = { fg = '#fc9867' },
  }
  for name, v in pairs(defs) do
    v.bg = 'NONE'; v.bold = true
    pcall(api.nvim_set_hl, 0, name, v)
  end
end

local function editor_rows()
  local top = 1
  local bottom = (vim.o.lines or 30) - 3
  if bottom < top then bottom = top end
  return top, bottom
end

local function row_ok(row)
  local cols = vim.o.columns or 100
  for _, c in ipairs(active) do
    -- 同じ行 or 近すぎる行に、まだ右端付近にいる弾幕がいたら避ける
    if math.abs(c.row - row) < M.cfg.row_gap and (c.col + c.width) > (cols - M.cfg.gap) then
      return false
    end
  end
  return true
end

local function spawn(text)
  ensure_hl()
  local cols = vim.o.columns or 100
  local width = vim.fn.strdisplaywidth(text) + 1
  local top, bottom = editor_rows()

  local candidates = {}
  for r = top, bottom do
    if row_ok(r) then candidates[#candidates + 1] = r end
  end
  if #candidates == 0 then return false end
  local row = candidates[math.random(#candidates)]

  local buf = api.nvim_create_buf(false, true)
  -- 最初は画面外（右端の外）。bg=NONE なので空白プレースホルダは見えない
  api.nvim_buf_set_lines(buf, 0, -1, false, { ' ' })
  vim.bo[buf].bufhidden = 'wipe'

  local ok, win = pcall(api.nvim_open_win, buf, false, {
    relative = 'editor', width = 1, height = 1,
    row = row, col = cols - 1,
    style = 'minimal', focusable = false, noautocmd = true, zindex = 200,
  })
  if not ok then
    pcall(api.nvim_buf_delete, buf, { force = true })
    return false
  end
  local hl = colors[math.random(#colors)]
  pcall(api.nvim_set_option_value, 'winhighlight', 'Normal:' .. hl .. ',NormalNC:' .. hl, { win = win })

  active[#active + 1] = {
    win = win, buf = buf, text = text, width = width,
    col = cols, row = row, entered = false, -- 画面外右(col=cols)から流し込む
    speed = M.cfg.speed_min + math.random() * (M.cfg.speed_max - M.cfg.speed_min),
  }
  return true
end

local function clip_right(text, max_w)
  if max_w <= 0 then return '', 0 end
  local chars = vim.fn.split(text, '\\zs')
  local out, w = {}, 0
  for _, ch in ipairs(chars) do
    local cw = vim.fn.strdisplaywidth(ch)
    if w + cw > max_w then break end
    out[#out + 1] = ch
    w = w + cw
  end
  return table.concat(out, ''), w
end

local function clip_left(text, off)
  if off <= 0 then return text, vim.fn.strdisplaywidth(text) end
  local chars = vim.fn.split(text, '\\zs')
  local removed, i = 0, 1
  while i <= #chars and removed < off do
    removed = removed + vim.fn.strdisplaywidth(chars[i])
    i = i + 1
  end
  local rest = table.concat(chars, '', i)
  return rest, vim.fn.strdisplaywidth(rest)
end

local function tick()
  local cols = vim.o.columns or 100
  for i = #active, 1, -1 do
    local c = active[i]
    c.col = c.col - c.speed
    local fc = math.floor(c.col)
    if fc >= cols then
      -- まだ完全に画面外の右。何も表示しない
    elseif fc + c.width > cols then
      -- 右端から流れ込んでくる途中: 先頭の見えている部分だけ表示
      local lead, lw = clip_right(c.text, cols - fc)
      if lw > 0 then
        pcall(api.nvim_buf_set_lines, c.buf, 0, -1, false, { lead })
        pcall(api.nvim_win_set_config, c.win, {
          relative = 'editor', row = c.row, col = fc, width = lw, height = 1,
        })
      end
    elseif fc >= 0 then
      if not c.entered then
        pcall(api.nvim_buf_set_lines, c.buf, 0, -1, false, { c.text })
        c.entered = true
      end
      pcall(api.nvim_win_set_config, c.win, {
        relative = 'editor', row = c.row, col = fc, width = c.width, height = 1,
      })
    else
      -- past the left edge: trim the text instead of moving (negative col gets clamped, so it'd otherwise stick)
      local rest, rw = clip_left(c.text, -fc)
      if rw <= 0 then
        pcall(api.nvim_win_close, c.win, true)
        table.remove(active, i)
      else
        pcall(api.nvim_buf_set_lines, c.buf, 0, -1, false, { rest })
        pcall(api.nvim_win_set_config, c.win, {
          relative = 'editor', row = c.row, col = 0, width = rw, height = 1,
        })
      end
    end
  end

  -- 前の弾幕からタイミングをずらして流す（横方向にばらけさせる）
  if #queue > 0 and (uv.now() - last_spawn) >= next_gap then
    if spawn(queue[1]) then
      table.remove(queue, 1)
      last_spawn = uv.now()
      local j = M.cfg.launch_jitter or 0
      next_gap = M.cfg.launch_gap_ms * (1 - j + math.random() * j * 2)
    end
  end

  if #active == 0 and #queue == 0 then
    M.stop()
  end
end

function M.start()
  if timer then return end
  timer = uv.new_timer()
  local interval = math.floor(1000 / M.cfg.fps)
  timer:start(interval, interval, vim.schedule_wrap(tick))
end

function M.stop()
  if timer then
    timer:stop(); timer:close(); timer = nil
  end
end

function M.push(text)
  if not text or text == '' then return end
  queue[#queue + 1] = text
  M.start()
end

function M.clear()
  for _, c in ipairs(active) do pcall(api.nvim_win_close, c.win, true) end
  active = {}
  queue = {}
  M.stop()
end

return M
