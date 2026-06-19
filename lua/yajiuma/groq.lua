local M = {}

local function read_key(cfg)
  local k = cfg.api_key_env and (vim.env[cfg.api_key_env] or os.getenv(cfg.api_key_env))
  if k and k ~= '' then return k end
  if cfg.api_key_file then
    local f = io.open(vim.fn.expand(cfg.api_key_file), 'r')
    if f then
      local c = f:read('*l'); f:close()
      if c and c ~= '' then return vim.trim(c) end
    end
  end
  return nil
end

function M.request(ctx, cfg, cb)
  local key = read_key(cfg)
  if not key or key == '' then
    cb(nil, 'APIキーが無い (' .. tostring(cfg.api_key_file or cfg.api_key_env) .. ')'); return
  end
  local base = cfg.base_url or 'https://api.groq.com/openai/v1'
  local body = vim.json.encode({
    model = cfg.model,
    max_tokens = 120,
    temperature = 0.9,
    messages = {
      { role = 'system', content = cfg.system_prompt },
      { role = 'user', content = ctx },
    },
  })
  vim.system({
    'curl', '-sS', base .. '/chat/completions',
    '-H', 'content-type: application/json',
    '-H', 'authorization: Bearer ' .. key,
    '--data-binary', '@-',
  }, { stdin = body, text = true }, vim.schedule_wrap(function(res)
    if res.code ~= 0 then cb(nil, 'curl失敗: ' .. (res.stderr or '')); return end
    local ok, data = pcall(vim.json.decode, res.stdout)
    if not ok or type(data) ~= 'table' then
      cb(nil, '解析失敗: ' .. (res.stdout or ''):sub(1, 120)); return
    end
    if data.error then
      cb(nil, (type(data.error) == 'table' and data.error.message) or tostring(data.error)); return
    end
    local c = data.choices and data.choices[1]
    cb(c and c.message and c.message.content, nil)
  end))
end

return M
