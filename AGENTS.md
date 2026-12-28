# 給 AI：怎麼替使用者安裝 fleet

fleet 裝在使用者自己的 Cloudflare 帳號，之後能以 root 操作他的機器。照下面的順序做，不要自己改用別的部署方式。

## 規則

- 不要請使用者把 bot token、主密鑰或任何密碼貼到對話裡。
- 不要讀取或顯示使用者填的 `setup.env` 和 `master-key.txt`；要確認有沒有填，用 `./setup.sh check`。
- 不要修改 `worker/`、`public/`、`schema.sql`。
- `setup.sh` 停下來時，把錯誤告訴使用者並照訊息處理。不要自行刪除 Cloudflare 上的資源，也不要刪 `wrangler.local.jsonc`。

## 先分清楚你在哪裡執行

- **本機**：你跑在使用者自己的電腦上，他能用編輯器打開這個資料夾。
- **雲端**：你跑在虛擬機或遠端沙箱，使用者碰不到這裡的檔案。密鑰改由他在 Cloudflare 後台填，不經過你。

不確定就問使用者，或當成雲端。

## 安裝

1. 確認環境：macOS、Linux 或 WSL，有 bash、curl、Node.js 22 以上。
2. 請使用者用 @BotFather 建立一個專用 Telegram bot。準備設定檔：`cp setup.env.example setup.env`。
   - 本機：請使用者自己填好，範本裡有說明。
   - 雲端：由你填 `FLEET_SECRETS=dashboard`、`FLEET_DOMAIN`，這些不是密鑰，可以在對話裡問。`TG_BOT_TOKEN` 留空，不要向使用者要。
   - 沒有網域可以把 `FLEET_DOMAIN` 留空，會用免費的 `workers.dev` 網址。使用者或他的機器在中國大陸時，先提醒他這種網址通常連不上，建議用自己的網域。
3. 執行 `npx --yes wrangler@4 whoami`。沒登入的話：
   - 本機：請使用者執行 `npx wrangler login`，在瀏覽器按同意。
   - 雲端：在背景執行 `npx --yes wrangler@4 login --device`，把顯示的網址與代碼給使用者，等他在瀏覽器核准。
4. 執行 `./setup.sh check`。這一步不會建立任何東西。
5. 把檢查結果的 Worker 名稱、網域和將建立的資源告訴使用者，**得到同意後**才執行 `./setup.sh`。需要幾分鐘，逾時請設 10 分鐘以上。
6. 中途失敗，排除原因後直接重跑 `./setup.sh`，會接著做。
7. 雲端：把 `setup.sh` 最後顯示的後台步驟轉告使用者，並把 `wrangler.local.jsonc` 交給他保存（裡面沒有密鑰）。全部完成後執行 `npx --yes wrangler@4 logout`，不要把他的 Cloudflare 登入留在這台機器。

## 裝完後，請使用者做

1. 本機：自己打開 `master-key.txt`，存進密碼管理器，再刪掉該檔與 `setup.env`。雲端：主密鑰就是他在後台填的 `MCP_TOKEN`。
2. 到 `https://<網域>/panel`（網址以 `setup.sh` 最後顯示的為準） 用主密鑰登入，先按「綁定 Telegram」再按 bot 的「開始」，然後替你產生一把專用密鑰，照頁面的設定接上。claude.ai 則新增自訂連接器 `https://<網域>/mcp`。
3. 重新開一個對話。你會看到 fleet 的工具，先呼叫 `list_machines`。

## 加入機器

呼叫 `register_machine` 取得一行安裝指令，請使用者在那台機器上用 root 執行。只支援 x86_64 Linux（systemd 或 OpenRC）。指令 30 分鐘內有效，只能用一次。

## 更新

`git pull` 後執行 `./setup.sh update`，需要原本的 `wrangler.local.jsonc`。不碰密鑰與資料。
