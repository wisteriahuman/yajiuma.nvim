local M = {}
local uv = vim.uv or vim.loop
local api = vim.api

local danmaku = require("yajiuma.danmaku")
local panel = require("yajiuma.panel")
local llm = require("yajiuma.groq")
local voice = require("yajiuma.voice")

local DEFAULT_PROMPT = [[
あなたは「野次馬」。プログラマが書いたコードを見て、短い「やじ」を投げるだけの存在。

絶対ルール:
- 出力はやじの一言だけ。1〜3行、1行に1つ。
- 各行は日本語で最大20文字。短く、パンチを効かせる。
- コード・コードブロック・修正案・説明・前置きは一切禁止。やじだけ。
- 実際の問題（変な命名/冗長/バグ/未処理のエラー/マジックナンバー/深いネスト/テスト不在）を
  ピンポイントで茶化す。ニコニコ動画や 2ch のノリ。ごくたまに素直に褒めてもよい。

例1 入力:
def f(x):
    return x+x+x+x
例1 出力:
x+x+x+xって正気か
fって名前やる気あるか

例2 入力:
data=[]
for i in range(0,10,1):
    data.append(i)
例2 出力:
range(0,10,1)で草
それ内包表記で1行

では次のコードにやじを飛ばせ。やじの一言だけ出力。
]]

local MOCK = {
  "その変数名で後悔するぞ",
  "ネスト深すぎだろ",
  "コメント0行で草",
  "それ無限ループでは？",
  "マジックナンバー直書きやめろ",
  "関数長すぎワロタ",
  "エラー握りつぶしてんぞ",
  "テストは？",
  "またその場しのぎか",
  "命名が雑",
  "インデント乱れてる",
  "おっ珍しくまともだな",
  "コピペしただろ今",
  "any で逃げるな",
  "ここ後で絶対バグる",
  "TODO 残ってますけど",
  "もう一回設計し直せ",
  "それ標準ライブラリにあるぞ",
}

M.config = {
  model = "llama-3.3-70b-versatile",
  base_url = "https://api.groq.com/openai/v1",
  api_key_env = "GROQ_API_KEY",
  api_key_file = nil,
  view = "danmaku",
  enabled = false,
  debounce_ms = 800,
  min_interval_ms = 4000,
  idle_interval_ms = 9000,
  mock = false,
  voice = false,
  voice_speaker = "3",
  system_prompt = DEFAULT_PROMPT,
}

local state = { timer = uv.new_timer(), idle = uv.new_timer(), last_call = 0, inflight = false }

local function dispatch(text)
  if not text then
    return
  end
  for line in (text .. "\n"):gmatch("(.-)\n") do
    line = vim.trim(line)
    line = line:gsub("^[%-%*%d%.%)%s]+", "") -- strip list/number markers the model adds
    if line ~= "" then
      if M.config.view == "danmaku" then
        danmaku.push(line)
      elseif M.config.view == "panel" then
        panel.add(line)
      end
      if M.config.voice then
        voice.speak(line)
      end
    end
  end
end
M.dispatch = dispatch

local function build_context()
  local buf = api.nvim_get_current_buf()
  local ft = vim.bo[buf].filetype
  local name = vim.fn.expand("%:t")
  if name == "" then
    name = "(無名)"
  end
  local cur = api.nvim_win_get_cursor(0)[1]
  local total = api.nvim_buf_line_count(buf)
  local from = math.max(1, cur - 40)
  local to = math.min(total, cur + 8)
  local lines = api.nvim_buf_get_lines(buf, from - 1, to, false)
  local numbered = {}
  for i, l in ipairs(lines) do
    numbered[#numbered + 1] = string.format("%4d  %s", from + i - 1, l)
  end
  return string.format(
    "ファイル: %s (filetype: %s)\nカーソルは %d 行目付近。直近の編集はこの辺り。\n--- コード ---\n%s",
    name,
    ft,
    cur,
    table.concat(numbered, "\n")
  )
end

local function do_heckle()
  if M.config.mock then
    local n = math.random(1, 2)
    local picked = {}
    for _ = 1, n do
      picked[#picked + 1] = MOCK[math.random(#MOCK)]
    end
    dispatch(table.concat(picked, "\n"))
    return
  end
  if state.inflight then
    return
  end
  state.inflight = true
  llm.request(build_context(), M.config, function(text, err)
    state.inflight = false
    if err then
      vim.notify("[野次馬] " .. err, vim.log.levels.WARN)
      return
    end
    dispatch(text)
  end)
end

local function maybe_heckle()
  if not M.config.enabled or M.config.view == "off" then
    return
  end
  if vim.bo[api.nvim_get_current_buf()].buftype ~= "" then
    return
  end
  if state.inflight then
    return
  end
  local now = uv.now()
  if now - state.last_call < M.config.min_interval_ms then
    return
  end
  state.last_call = now
  do_heckle()
end

local function on_change()
  if not M.config.enabled or M.config.view == "off" then
    return
  end
  if vim.bo[api.nvim_get_current_buf()].buftype ~= "" then
    return
  end
  state.timer:stop()
  state.timer:start(M.config.debounce_ms, 0, vim.schedule_wrap(maybe_heckle))
end

local function start_idle()
  state.idle:stop()
  if (M.config.idle_interval_ms or 0) <= 0 then
    return
  end
  state.idle:start(M.config.idle_interval_ms, M.config.idle_interval_ms, vim.schedule_wrap(maybe_heckle))
end

function M.set_view(v)
  if v ~= "danmaku" and v ~= "panel" and v ~= "off" then
    vim.notify("[野次馬] view は danmaku | panel | off", vim.log.levels.WARN)
    return
  end
  danmaku.clear()
  if v ~= "panel" then
    panel.close()
  end
  M.config.view = v
  M.config.enabled = (v ~= "off")
  if v == "panel" then
    panel.open()
  end
  vim.notify("[野次馬] view = " .. v .. (M.config.enabled and " (ON)" or " (OFF)"))
end

function M.toggle()
  M.config.enabled = not M.config.enabled
  if not M.config.enabled then
    danmaku.clear()
    panel.close()
  elseif M.config.view == "panel" then
    panel.open()
  end
  vim.notify("[野次馬] " .. (M.config.enabled and "ON" or "OFF") .. " (view=" .. M.config.view .. ")")
end

function M.heckle_now(arg)
  if arg and arg ~= "" then
    dispatch(arg)
  else
    do_heckle()
  end
end

function M.toggle_voice()
  M.config.voice = not M.config.voice
  if not M.config.voice then
    voice.clear()
  end
  vim.notify("[野次馬] 読み上げ " .. (M.config.voice and "ON" or "OFF"))
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
  math.randomseed(os.time())
  voice.cfg.speaker = M.config.voice_speaker

  local grp = api.nvim_create_augroup("Yajiuma", { clear = true })
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = grp,
    callback = on_change,
  })
  start_idle()

  api.nvim_create_user_command("YajiumaToggle", function()
    M.toggle()
  end, {})
  api.nvim_create_user_command("YajiumaView", function(o)
    M.set_view(o.args)
  end, {
    nargs = 1,
    complete = function()
      return { "danmaku", "panel", "off" }
    end,
  })
  api.nvim_create_user_command("YajiumaHeckle", function(o)
    M.heckle_now(o.args)
  end, { nargs = "?" })
  api.nvim_create_user_command("YajiumaVoice", function()
    M.toggle_voice()
  end, {})

  if M.config.enabled and M.config.view == "panel" then
    panel.open()
  end
end

return M
