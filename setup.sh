#!/usr/bin/env bash
# fleet 安裝與更新。需要 Node.js 22 以上、curl，以及已執行過 wrangler login。
#   ./setup.sh           第一次安裝
#   ./setup.sh update    換成新版檔案後更新，不碰密鑰與資料
set -euo pipefail
cd "$(dirname "$0")"
die() { echo "錯誤：$*" >&2; exit 1; }
wr() { npx --yes wrangler@4 "$@"; }
CONF=wrangler.local.jsonc
command -v node >/dev/null && command -v curl >/dev/null || die "需要 Node.js 與 curl"

release() {
  local name; name=$(sed -n 's/^  "name": "\(.*\)",$/\1/p' "$CONF")
  wr d1 execute "$name" --remote --yes --file schema.sql -c "$CONF"
  wr deploy -c "$CONF"
}

if [ "${1:-}" = update ]; then
  [ -s "$CONF" ] || die "找不到 $CONF，請把安裝時產生的檔案放回這個資料夾"
  release; echo "更新完成"; exit
fi
[ -z "${1:-}" ] || die "不認得的參數：$1"
[ ! -e "$CONF" ] || die "$CONF 已存在。更新請用 ./setup.sh update；重新安裝會換掉簽章金鑰，所有機器都會斷線"

wr whoami >/dev/null || die "請先執行 npx wrangler login"
read -rp "Worker 名稱 [fleet]：" NAME; NAME=${NAME:-fleet}
[[ $NAME =~ ^[a-z0-9][a-z0-9-]{0,50}$ ]] || die "名稱只能用小寫英數與 -"
read -rp "網域（已在你的 Cloudflare 帳號，如 fleet.example.com）：" DOMAIN
[[ $DOMAIN =~ ^[a-z0-9.-]+\.[a-z]{2,}$ ]] || die "網域格式錯誤"
echo "請用專用的 Telegram bot（找 @BotFather 建立），並先對它傳一則訊息"
read -rsp "Bot token：" TG_BOT_TOKEN; echo
[[ $TG_BOT_TOKEN =~ ^[0-9]+:[A-Za-z0-9_-]+$ ]] || die "bot token 格式錯誤"
read -rp "你的 Telegram 數字 ID（可問 @userinfobot）：" TG_CHAT_ID
[[ $TG_CHAT_ID =~ ^[0-9]+$ ]] || die "要是數字"

# token 走 stdin，不出現在行程參數裡
tg() { printf 'url = "https://api.telegram.org/bot%s/%s"\n' "$TG_BOT_TOKEN" "$1" | curl -fsS -m 20 -K - "${@:2}"; }
hook=$(tg getWebhookInfo | node -pe 'JSON.parse(require("fs").readFileSync(0)).result.url') || die "bot token 無效"
[ -z "$hook" ] || [ "$hook" = "https://$DOMAIN/tg/webhook" ] || die "這個 bot 已有別的 webhook，請換一個專用 bot"
tg sendMessage -d "chat_id=$TG_CHAT_ID" -d "text=fleet 正在安裝" >/dev/null || die "傳不到你的 Telegram，請先對 bot 傳一則訊息"

echo "建立 D1 與 KV…"
D1_ID=$(wr d1 create "$NAME" | grep -oE '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' | head -1) || true
[ -n "$D1_ID" ] || die "建立 D1 失敗；若已有同名資料庫，請換一個名稱"
KV_ID=$(wr kv namespace create "$NAME-oauth" | grep -oE '\b[0-9a-f]{32}\b' | head -1) || true
[ -n "$KV_ID" ] || die "建立 KV 失敗；剛建立的 D1「$NAME」請到 Cloudflare 後台刪除後再試"
sed "s/__NAME__/$NAME/g; s/__DOMAIN__/$DOMAIN/g; s/__D1_ID__/$D1_ID/; s/__KV_ID__/$KV_ID/" wrangler.jsonc > "$CONF"
release

KEY=$(node -pe 'require("crypto").randomBytes(32).toString("hex")')
HOOK=$(node -pe 'require("crypto").randomBytes(32).toString("hex")')
KEY=$KEY HOOK=$HOOK T=$TG_BOT_TOKEN C=$TG_CHAT_ID node -e '
  const c = require("crypto"), e = process.env;
  const signing = c.generateKeyPairSync("ed25519").privateKey.export({ format: "der", type: "pkcs8" }).toString("base64");
  process.stdout.write(JSON.stringify({ MCP_TOKEN_SHA256: c.createHash("sha256").update(e.KEY).digest("hex"), SIGNING_KEY: signing, TG_BOT_TOKEN: e.T, TG_CHAT_ID: e.C, TG_WEBHOOK_SECRET: e.HOOK }));
' | wr secret bulk -c "$CONF"
tg setWebhook -d "url=https://$DOMAIN/tg/webhook" -d "secret_token=$HOOK" -d 'allowed_updates=["callback_query","message"]' >/dev/null

cat <<END

安裝完成（網域憑證可能要等幾分鐘）

面板：https://$DOMAIN/panel
主密鑰：$KEY

主密鑰只顯示這一次，請存進密碼管理器。用它登入面板，再替每個 AI 各產生一把密鑰。
請保留 $CONF，更新時要用。
END
