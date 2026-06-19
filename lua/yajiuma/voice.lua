local M = {}

local src = debug.getinfo(1, 'S').source:sub(2)
local root = vim.fn.fnamemodify(src, ':h:h:h')
local SCRIPT = root .. '/scripts/voicevox.py'

local queue = {}
local playing = false

M.cfg = { speaker = '3', max_queue = 4 }

local function play_next()
  if #queue == 0 then playing = false; return end
  playing = true
  local text = table.remove(queue, 1)
  vim.system({ 'python3', SCRIPT, text, tostring(M.cfg.speaker) }, {},
    vim.schedule_wrap(function() play_next() end))
end

function M.speak(text)
  if not text or text == '' then return end
  if #queue >= M.cfg.max_queue then return end -- drop when playback can't keep up
  queue[#queue + 1] = text
  if not playing then play_next() end
end

function M.clear()
  queue = {}
end

return M
