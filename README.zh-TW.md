# fleet

[English](README.md)｜[简体中文](README.zh-CN.md)｜繁體中文

讓 AI 管理你的 VPS：記得每台機器是什麼、改過什麼、踩過哪些坑；危險操作先傳到你的 Telegram，你按核准才執行。

透過 MCP 連接 Claude、Codex、Gemini CLI 等工具。整套裝在**你自己的 Cloudflare 帳號**，作者碰不到你的機器和資料。

> 免費使用，但不是開源軟體。這裡只提供編譯後的檔案，條款見 [LICENSE](LICENSE)。

## 安裝：跟 AI 說一句話

在 Claude Code、Codex 等能執行指令的 AI 裡說：

```
幫我部署 https://github.com/Nan7Li/fleet-release
```

AI 會做完大部分的事，需要你時會一步一步帶你：登入 Cloudflare、建一個 Telegram bot、填兩個密鑰、按一下綁定。不用懂程式，也不需要先買網域。

**密鑰不要貼到對話裡**，AI 也不該向你要。

> 給 AI：請先讀 [AGENTS.md](AGENTS.md)，照裡面的步驟做，用使用者的語言回覆。

## 能做什麼

- **一份機器資料**：用途、線路、到期日、服務與對外的埠，每個 AI 看到的都一樣
- **操作**：執行指令、改設定（失敗自動回復）、傳檔、多台一起做
- **核准**：會改東西的操作要你在 Telegram 按核准，也可以限時免核准；`/lockdown` 一鍵鎖定
- **線路學習**：記住每條路通不通、快不快、效果好不好，試過不行的不會重試
- **經驗與糾正**：你糾正過的事排在最前面，AI 動手前一定會看到
- **告警**：離線、快到期、有沒寫日誌的變動，都會通知你

## 需要準備

- Cloudflare 帳號。網域可有可無，見下方「沒有網域」
- 一個專用的 Telegram bot（找 @BotFather 建立）
- 能執行指令的 AI：跑在你的電腦上（macOS、Linux 或 WSL），或跑在雲端都可以，要有 Node.js 22 以上
- 被管理的機器：x86_64 Linux，用 systemd 或 OpenRC（Debian、Ubuntu、Alpine 等）。目前不支援 ARM

## 語言

面板、Telegram 訊息、工具說明與錯誤訊息都有繁體中文、簡體中文和英文。安裝時選一種；之後要換，在 `setup.env` 寫 `FLEET_LANG=zh-TW`（或 `zh-CN`、`en`），再執行 `./setup.sh update`。機器上的 agent 重新執行一次下方的更新指令後才會換。你自己寫的機器資料與日誌不會被翻譯。

## 沒有網域

`FLEET_DOMAIN` 留空就好，會用 Cloudflare 免費的網址，例如 `https://fleet.你的帳號.workers.dev`，功能一樣。第一次用 Workers 的帳號，請先到 Cloudflare 後台打開一次 Workers 頁面。

- `workers.dev` 在中國大陸通常連不上。你的電腦或要管理的機器在那裡，請用自己的網域。
- 之後要換成自己的網域，每台機器的 agent 都要重新接一次。打算長期用的話，建議一開始就用自己的網域。

## 自己裝

```sh
git clone https://github.com/Nan7Li/fleet-release && cd fleet-release
npx wrangler login
./setup.sh
```

照提示填就好，中途失敗可以直接重跑。主密鑰會存在 `master-key.txt`，請存進密碼管理器後刪掉那個檔案。

## 接上 AI

打開 `https://你的網域/panel`，用主密鑰登入。先按「綁定 Telegram」，再按 bot 的「開始」，之後核准與告警都會傳給你；然後替每個 AI 各產生一把密鑰，頁面會給填好的設定。claude.ai 則是新增自訂連接器，填 `https://你的網域/mcp`。

接好後對 AI 說：「幫我把一台新機器加進 fleet」，它會給你一行指令，貼到機器上用 root 執行。

## 更新

在原本的資料夾執行 `git pull`，再執行 `./setup.sh update`（要保留 `wrangler.local.jsonc`）。機器上的 agent 用這行更新：

```sh
curl -fsSL https://你的網域/install.sh | sh
```

0.6.0 以前的 agent 可以照常用，但更新之前，讀 `/var/log` 的檔案每次都要你核准。

## Telegram 指令

`/mcp` 連接方式、`/auto` 限時免核准、`/off` 結束免核准、`/learn` 開關線路自動測試、`/lockdown` 緊急鎖定、`/unlock` 解除

## 手機遺失

登入面板、授權 AI、改綁 Telegram 都要你在 Telegram 按同意，所以光有主密鑰接管不了。進不去原本的 Telegram 帳號時：

1. 到 Cloudflare 後台打開這個 Worker → Settings → Variables and Secrets，新增 `RECOVERY_MODE`，值填 `on`（類型選 Secret），按 Deploy。
2. 登入面板，綁定新的 Telegram 帳號。
3. **立刻刪掉 `RECOVERY_MODE`。** 開著的時候，只要有主密鑰就能登入。

請替 Cloudflare 帳號開啟兩步驟驗證：控制那個帳號的人就能控制 fleet。

## 安全須知

- 懷疑主密鑰外流時，到 Cloudflare 後台換掉 `MCP_TOKEN`，所有面板與 OAuth 登入會立刻失效。
- 超過 90 天沒用的 agent 密鑰會自動停用。
- 太長的核准會附上全文檔案，請看完再核准；看不見的字元會顯示成 `⟨U+202E⟩` 這樣。
- agent 以 root 執行，拿到主密鑰的人等於能送出操作。請妥善保管，平常只用面板發的密鑰。
- 判斷哪些操作免核准、遮蔽輸出裡的密碼，靠的是文字比對，不是沙箱。核准前請看清楚內容。
- 不要把密碼或私鑰寫進機器資料。

## 移除

機器上：`curl -fsSL https://你的網域/install.sh | sh -s -- --uninstall`

再到 Cloudflare 後台刪除 Worker、D1 資料庫與 KV。
