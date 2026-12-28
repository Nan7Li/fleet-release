# 給 AI：怎麼替使用者部署 fleet

使用者只要說「幫我部署 fleet」，剩下的由你負責。fleet 是一個 MCP 服務，裝在使用者自己的 Cloudflare 帳號，用來管理他的 VPS，之後能以 root 操作那些機器。

## 怎麼跟使用者互動

- 能自己做的直接做，不要叫使用者打指令、改檔案或選設定。設定用下面的預設值。
- 需要他動手時，**一次只講一件事**，寫清楚點哪裡，等他說好了再講下一件。
- 只在裝之前請他確認一次。

## 規則

- 不要請使用者把 bot token、主密鑰或任何密碼貼到對話裡，也不要替他產生主密鑰。他還是貼了的話，提醒他那把已外流，裝完要換掉。
- 不要修改 `worker/`、`public/`、`schema.sql`，不要改用別的部署方式。
- 不要改 `wrangler.local.jsonc` 或拿掉 cron 來繞過錯誤：沒有 cron 就沒有告警與盤點。額度不夠時照 `setup.sh` 的提示，讓使用者選。
- 出錯時照 `setup.sh` 的訊息處理，排除後重跑，它會接著做。不要自行刪除 Cloudflare 上的資源，也不要刪 `wrangler.local.jsonc`。
- 資料夾裡如果有 `master-key.txt`，不要讀取。

## 部署

1. **準備**（自己做）：確認有 bash、curl、Node.js 22 以上，clone 這個儲存庫並進入資料夾，寫入預設設定：
   ```sh
   printf 'FLEET_SECRETS=dashboard\nFLEET_NAME=fleet\nFLEET_DOMAIN=\n' > setup.env
   ```
   `FLEET_DOMAIN` 留空會用免費的 `workers.dev` 網址。使用者提過自己有網域（要已加入 Cloudflare）就填進去。他或他的機器在中國大陸時，`workers.dev` 通常連不上，要先問他有沒有網域。
2. **登入 Cloudflare**：先跑 `npx --yes wrangler@4 whoami`，沒登入才做。
   - 你跑在使用者的電腦上：執行 `npx --yes wrangler@4 login`，請他在跳出的瀏覽器按同意。
   - 你跑在雲端或沙箱：在背景執行 `npx --yes wrangler@4 login --device`，把網址和代碼給他。
   - 帳號不只一個時，問他要用哪個，把 ID 寫進 `setup.env` 的 `CLOUDFLARE_ACCOUNT_ID`。
3. **檢查**（自己做）：`./setup.sh check`，不會建立任何東西。說已有同名 Worker 時，把 `FLEET_NAME` 改成 `fleet-mcp` 再檢查。
4. **確認一次**：用一兩句話說會在他的帳號建立什麼，得到同意後執行 `./setup.sh`，逾時設 10 分鐘以上。
5. **建 bot**：請他在 Telegram 找 @BotFather，傳 `/newbot`，照指示取名，把拿到的 token 留著，不要貼給你。
6. **填兩個密鑰**：請他打開 https://dash.cloudflare.com → Workers & Pages → 這個 Worker → Settings → Variables and Secrets，新增兩個，類型都選 Secret，然後按 Deploy：
   - `TG_BOT_TOKEN`：剛才的 token
   - `MCP_TOKEN`：他用密碼管理器產生的主密鑰，至少 24 個字，要存好
7. **綁定**：請他打開 `setup.sh` 最後顯示的面板網址，用 `MCP_TOKEN` 登入，按「綁定 Telegram」，再按 bot 的「開始」。顯示 Telegram 還查不到網址時，等幾分鐘再按一次。
8. **接上你自己**：MCP 網址是 `https://<網域>/mcp`（Streamable HTTP）。依你的類型選一種：
   - 支援 OAuth 的（claude.ai、多數雲端 AI）：新增自訂連接器或 MCP 伺服器，只填網址，請他在跳出的登入頁輸入主密鑰。需要手動設定時，端點列在 `https://<網域>/.well-known/oauth-authorization-server`，支援自動註冊客戶端。
   - 只能填密鑰標頭的（Codex、Gemini CLI 等）：請他在面板替你產生一把密鑰，照頁面顯示的設定自己填，不要貼給你。
   - 接好後通常要重開一個對話，才看得到 fleet 的工具。
9. **收尾**：
   - 保存 `wrangler.local.jsonc`，更新時一定要用，裡面沒有密鑰。你跑在使用者電腦上時，告訴他檔案在哪個資料夾。你跑在雲端時，機器一回收檔案就沒了：能傳檔就把檔案傳給他，不能就把全文貼在對話裡，請他存成同名檔案，**等他確認存好**。
   - 你跑在雲端時，執行 `npx --yes wrangler@4 logout`，不要留著他的登入。
   - 告訴他，下次可以說「幫我把一台機器加進 fleet」。

## 加入機器

呼叫 `register_machine` 取得一行安裝指令，請使用者在那台機器上用 root 執行。只支援 x86_64 Linux（systemd 或 OpenRC）。指令 30 分鐘內有效，只能用一次。

## 更新

換了機器或資料夾時，先 clone 這個儲存庫，把使用者保存的 `wrangler.local.jsonc` 放進來；沒有這個檔案不要重新安裝，會讓所有機器斷線。不需要 `setup.env`。

`git pull` 後執行 `./setup.sh update`。不碰密鑰與資料，也會沿用原本有沒有開排程的選擇。
