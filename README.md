# yajiuma.nvim 🗣️

**コードを書くと、AIの野次馬がリアルタイムでやじを飛ばしてくる Neovim プラグイン。**

ニコニコ動画みたいにコメントが画面を流れる「弾幕」モードと、右ペインにコメント欄が生える「panel」モードを切り替えられる。常時表示はウザいので既定は OFF。

## なにが起きるか

コードを編集して手を止めると、その付近のコードを AI が読んで、短くて鋭いやじを投げてくる。

- `その変数名で後悔するぞ`
- `ネスト深すぎだろ`
- `エラー握りつぶしてんぞ`
- `おっ珍しくまともだな`

## ビューモード

| モード | 説明 |
|--------|------|
| `danmaku` | コメントが右→左へ流れる（ニコニコ動画ふう）。既定 |
| `panel` | 右に縦ペインが生え、やじがログで溜まる（コメント欄ふう） |
| `off` | 黙らせる |

```vim
:YajiumaToggle         " ON/OFF（ビューは保持）
:YajiumaView danmaku   " 弾幕 / panel / off
:YajiumaHeckle         " 今すぐ1発投げさせる
:YajiumaHeckle 黙れ    " 指定テキストをそのまま流す
:YajiumaVoice          " 読み上げ ON/OFF
```

## AI バックエンド（Groq）

Groq の OpenAI 互換 API を `curl` で叩く（`llama-3.3-70b-versatile`・〜0.3s・無料枠）。キーは環境変数 `GROQ_API_KEY` か `api_key_file` から読む。

```sh
mkdir -p ~/.config/yajiuma && umask 077
printf '%s' "$YOUR_GROQ_KEY" > ~/.config/yajiuma/key   # chmod 600
```

`base_url` を変えれば他の OpenAI 互換エンドポイント（ローカル Ollama 等）にも向けられる。キーもネットも無しで試すなら `mock = true`（缶詰やじが流れる）。

## インストール（lazy.nvim）

```lua
{
  'wisteriahuman/yajiuma.nvim',
  event = 'VeryLazy',
  keys = {
    { '<leader>yy', '<cmd>YajiumaToggle<cr>',       desc = '野次馬 ON/OFF' },
    { '<leader>yd', '<cmd>YajiumaView danmaku<cr>', desc = '野次馬: 弾幕' },
    { '<leader>yp', '<cmd>YajiumaView panel<cr>',   desc = '野次馬: コメント欄' },
    { '<leader>yo', '<cmd>YajiumaView off<cr>',     desc = '野次馬: OFF' },
    { '<leader>yv', '<cmd>YajiumaVoice<cr>',         desc = '野次馬: 読み上げ' },
  },
  config = function()
    require('yajiuma').setup({
      api_key_file = '~/.config/yajiuma/key', -- Groqキー（git管理外, chmod 600）
      voice        = true,                    -- VOICEVOX 読み上げ
    })
  end,
}
```

## 読み上げ（VOICEVOX）

`voice = true` で、やじを VOICEVOX が読み上げる（重ならないようキューで直列再生）。

- 要: VOICEVOX エンジンが起動中（`http://127.0.0.1:50021`）
- `voice_speaker = '3'`（3 = ずんだもん。話者IDは `GET /speakers`）
- エンジンが落ちていても本体は動く（読み上げだけ無音）

## 設定

```lua
require('yajiuma').setup({
  model            = 'llama-3.3-70b-versatile',
  base_url         = 'https://api.groq.com/openai/v1',
  api_key_env      = 'GROQ_API_KEY',
  api_key_file     = '~/.config/yajiuma/key',
  view             = 'danmaku',          -- danmaku | panel | off
  enabled          = false,              -- 既定OFF。:YajiumaToggle で開始
  debounce_ms      = 1500,               -- 編集が止まってから投げるまで
  min_interval_ms  = 4000,               -- 連打防止の下限
  idle_interval_ms = 9000,               -- 編集してなくても定期的に。0で無効
  mock             = false,
  voice            = false,
  voice_speaker    = '3',
  system_prompt    = [[...]],            -- 口調を変えたければここ
})
```

弾幕の見た目は `require('yajiuma.danmaku').cfg`（`fps` / `speed_min` / `speed_max` / `gap`）、コメント欄の幅は `require('yajiuma.panel').cfg.width` で調整可。

## 必要環境

- Neovim 0.10+（`vim.system` を使用）
- `curl`
- Groq のキー（または `base_url` を向けた OpenAI 互換エンドポイント。`mock=true` なら不要）
- 読み上げを使うなら VOICEVOX エンジン + `python3`

## 口調を変える

`system_prompt` を差し替えるだけ。「短く・1行1つ・的確に」のルールを残すと弾幕が成立しやすい。

## License

MIT
