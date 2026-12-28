#!/usr/bin/env bash
# fleet 安裝與更新。需要 Node.js 22 以上、curl，以及已執行過 npx wrangler login。
#   ./setup.sh check     只檢查，不建立任何東西
#   ./setup.sh           安裝；中途失敗可以直接重跑，會從斷掉的地方接著做
#   ./setup.sh update    換成新版檔案後更新，不碰密鑰與資料
# 檔案不在使用者自己的電腦上（雲端 AI）時，在 setup.env 寫 FLEET_SECRETS=dashboard：
# bot token 與主密鑰改由使用者在 Cloudflare 後台填，不經過這台機器。
# 由最外層的 setup.sh 依語言呼叫，不要直接執行。
# 設定寫在 setup.env；沒寫的，在終端機裡會逐項詢問。
set -euo pipefail
cd "$(dirname "$0")/../.."
FLEET_LANG=zh-TW
umask 077
die() { echo "錯誤：$*" >&2; exit 1; }
wr() { npx --yes wrangler@4 "$@"; }
CONF=wrangler.local.jsonc KEYFILE=master-key.txt
MODE=${1:-install}
case $MODE in install|check|update) ;; *) die "不認得的參數：$MODE";; esac
command -v node >/dev/null && command -v curl >/dev/null || die "需要 Node.js 與 curl"
[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ] || die "Node.js 要 22 以上"

# 只讀認得的欄位，不執行檔案內容
FLEET_NAME= FLEET_DOMAIN= TG_BOT_TOKEN= FLEET_SECRETS= FLEET_CRON=
if [ -f setup.env ]; then
  chmod 600 setup.env # 裡面可能有 bot token
  while IFS='=' read -r k v || [ -n "$k" ]; do
    v=${v%$'\r'}; v=${v#\"}; v=${v%\"}
    case $k in
      FLEET_NAME|FLEET_DOMAIN|TG_BOT_TOKEN|FLEET_SECRETS|FLEET_CRON) printf -v "$k" %s "$v";;
      CLOUDFLARE_ACCOUNT_ID) [ -z "$v" ] || export CLOUDFLARE_ACCOUNT_ID=$v;;
    esac
  done < setup.env
fi

case $FLEET_CRON in ""|on|off) ;; *) die "FLEET_CRON 只能留空，或填 on、off";; esac

put() { # 把 CONF 裡的佔位符換成值
  F=$CONF K=$1 V=$2 node -e 'const fs=require("fs"),e=process.env;fs.writeFileSync(e.F,fs.readFileSync(e.F,"utf8").split(e.K).join(e.V))'
}
field() { sed -n "$1" "$CONF" | head -1; }
release() {
  wr d1 execute "$FLEET_NAME" --remote --yes --file schema.sql -c "$CONF"
  # 沒指定就沿用上次的選擇；它記在 CONF 裡，setup.env 不見了也不會變
  if [ -z "$FLEET_CRON" ] && grep -qE '"crons": *\[ *\]' "$CONF"; then FLEET_CRON=off; fi
  local crons='["*/5 * * * *"]'; [ "$FLEET_CRON" != off ] || crons='[]'
  F=$CONF V=$crons L=lang/$FLEET_LANG node -e '
    const fs = require("fs"), e = process.env; let s = fs.readFileSync(e.F, "utf8"); const re = /"crons": *\[[^\]]*\]/;
    if (!re.test(s)) { console.error("錯誤：" + e.F + " 少了 triggers 設定，請照 wrangler.template.jsonc 補回"); process.exit(1); }
    s = s.replace(re, () => "\"crons\": " + e.V);
    // 語言 = 用哪一份 Worker 與安裝檔；舊版安裝的路徑也在這裡換掉
    for (const [k, v] of [["main", e.L + "/worker.js"], ["directory", "./" + e.L + "/public"]]) {
      const m = new RegExp("\"" + k + "\": *\"[^\"]*\"");
      if (!m.test(s)) { console.error("錯誤：" + e.F + " 少了 " + k + " 設定，請照 wrangler.template.jsonc 補回"); process.exit(1); }
      s = s.replace(m, () => "\"" + k + "\": \"" + v + "\"");
    }
    fs.writeFileSync(e.F, s);'
  if wr deploy -c "$CONF" 2>&1 | tee "$CONF.log"; then
    [ "$FLEET_CRON" != off ] || echo "注意：沒有排程，離線與到期告警、定時盤點、線路自動測試都不會運作。有額度後在 setup.env 寫 FLEET_CRON=on，再跑 ./setup.sh update"
    return
  fi
  if grep -qiE '(limit|exceed|maximum).*cron|cron.*(limit|exceed|maximum)' "$CONF.log"; then
    die "這個 Cloudflare 帳號的 cron 排程已用完。請使用者選一個：到後台刪掉不用的 cron（或升級付費方案）再重跑；或在 setup.env 寫 FLEET_CRON=off 先裝，但離線與到期告警、定時盤點、線路自動測試都不會運作"
  fi
  die "部署失敗。沒有自己的網域時，請先到 Cloudflare 後台打開一次 Workers 頁面，讓它建立 workers.dev 網址，再重跑"
}
# 有簽章金鑰 = 裝完了。查不到要停下來，不能當成沒裝：換掉金鑰會讓所有機器斷線
installed() {
  local list; list=$(wr secret list -c "$CONF" 2>&1) || {
    case $list in *10007*|*"does not exist"*|*"not found"*) return 1;; esac
    die "查不到目前的安裝狀態，稍後再試：$list"
  }
  case $list in *SIGNING_KEY*) return 0;; *) return 1;; esac
}

if [ -s "$CONF" ]; then
  FLEET_NAME=$(field 's/^  "name": "\(.*\)",$/\1/p')
  FLEET_DOMAIN=$(field 's|.*"PUBLIC_URL": "https://\(.*\)".*|\1|p')
  [ "$FLEET_DOMAIN" != __DOMAIN__ ] || FLEET_DOMAIN=
fi
if [ "$MODE" = update ]; then
  [ -s "$CONF" ] || die "找不到 $CONF，請把安裝時產生的檔案放回這個資料夾"
  release; echo "更新完成"; exit
fi

ask() { # 變數名、說明、預設值、是否隱藏
  [ -z "${!1}" ] || return 0
  if [ -t 0 ]; then
    local a; if [ -n "${4:-}" ]; then read -rsp "$2：" a; echo; else read -rp "$2${3:+ [$3]}：" a; fi
    printf -v "$1" %s "${a:-$3}"
  elif [ -n "$3" ]; then printf -v "$1" %s "$3"
  else MISSING="${MISSING:-} $1"; fi
}
MISSING=
ask FLEET_NAME "Worker 名稱" fleet
if [ -t 0 ] && [ ! -s "$CONF" ] && [ -z "$FLEET_DOMAIN" ]; then
  read -rp "網域（已在你的 Cloudflare 帳號，如 fleet.example.com；沒有就按 Enter，用免費的 workers.dev）：" FLEET_DOMAIN
fi
case $FLEET_SECRETS in ""|dashboard) ;; *) die "FLEET_SECRETS 只能留空或填 dashboard";; esac
DASH=; [ -z "$FLEET_SECRETS" ] || DASH=1
[ -z "$DASH" ] || [ -z "$TG_BOT_TOKEN" ] || die "FLEET_SECRETS=dashboard 時不要在 setup.env 填 TG_BOT_TOKEN，請移除"
[ -n "$DASH" ] || ask TG_BOT_TOKEN "專用 Telegram bot 的 token（找 @BotFather 建立）" "" hide
[ -z "$MISSING" ] || die "setup.env 還沒填：$MISSING"
[[ $FLEET_NAME =~ ^[a-z0-9][a-z0-9-]{0,50}$ ]] || die "FLEET_NAME 只能用小寫英數與 -"
[ -z "$FLEET_DOMAIN" ] || [[ $FLEET_DOMAIN =~ ^[a-z0-9.-]+\.[a-z]{2,}$ ]] || die "FLEET_DOMAIN 格式錯誤，只填網域，不含 https://"
[ -n "$DASH" ] || [[ $TG_BOT_TOKEN =~ ^[0-9]+:[A-Za-z0-9_-]+$ ]] || die "TG_BOT_TOKEN 格式錯誤"

WHO=$(wr whoami 2>&1) || die "還沒登入 Cloudflare，請先執行 npx wrangler login"
case $WHO in *"not authenticated"*) die "還沒登入 Cloudflare，請先執行 npx wrangler login";; esac
# token 走 stdin，不出現在行程參數裡
tg() { printf 'url = "https://api.telegram.org/bot%s/%s"\n' "$TG_BOT_TOKEN" "$1" | curl -fsS -m 20 -K - "${@:2}"; }
if [ -z "$DASH" ]; then
HOOKED=$(tg getWebhookInfo | node -pe 'JSON.parse(require("fs").readFileSync(0)).result.url') || die "TG_BOT_TOKEN 無效，或連不到 Telegram"
[ -z "$HOOKED" ] || [ "$HOOKED" = "https://$FLEET_DOMAIN/tg/webhook" ] || die "這個 bot 已有別的 webhook，請換一個專用 bot"
fi
if [ ! -s "$CONF" ]; then
  if wr deployments list --name "$FLEET_NAME" >/dev/null 2>&1; then die "帳號裡已有名為 $FLEET_NAME 的 Worker，為避免蓋掉它，請換 FLEET_NAME"; fi
elif installed; then
  die "已經安裝過了。更新請用 ./setup.sh update"
fi
if [ "$MODE" = check ]; then
  WHERE="免費的 workers.dev 網址（部署後才知道完整網址）"; [ -z "$FLEET_DOMAIN" ] || WHERE="https://$FLEET_DOMAIN"
  echo "檢查通過。將安裝 Worker「$FLEET_NAME」到 $WHERE ，並建立同名 D1 與 KV「$FLEET_NAME-oauth」"
  exit
fi

[ -s "$CONF" ] || { cp wrangler.template.jsonc "$CONF"; put __NAME__ "$FLEET_NAME"
  # 限流編號整個帳號共用，每套各取一組，才不會和另一套 fleet 算在一起
  BASE=$(node -p 'require("crypto").randomInt(1000, 200000000)')
  for i in 1 2 3 4; do put "\"710$i\"" "\"$BASE$i\""; done
  if [ -n "$FLEET_DOMAIN" ]; then put __DOMAIN__ "$FLEET_DOMAIN"
  else put '"workers_dev": false' '"workers_dev": true'; put '  "routes": [{ "pattern": "__DOMAIN__", "custom_domain": true }],
' ''; fi
}
if grep -q __D1_ID__ "$CONF"; then
  echo "建立 D1…"
  OUT=$(wr d1 create "$FLEET_NAME" 2>&1) || die "建立 D1 失敗：$OUT"
  ID=$(grep -oE '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' <<<"$OUT" | head -1) || true
  [ -n "$ID" ] || die "看不懂 D1 的回應：$OUT"
  put __D1_ID__ "$ID"
fi
if grep -q __KV_ID__ "$CONF"; then
  echo "建立 KV…"
  OUT=$(wr kv namespace create "$FLEET_NAME-oauth" 2>&1) || die "建立 KV 失敗：$OUT"
  ID=$(grep -oE '[0-9a-f]{32}' <<<"$OUT" | head -1) || true
  [ -n "$ID" ] || die "看不懂 KV 的回應：$OUT"
  put __KV_ID__ "$ID"
fi
release
if [ -z "$FLEET_DOMAIN" ]; then
  # 網址要部署後才知道，寫進設定再部署一次
  FLEET_DOMAIN=$(grep -oE 'https://[a-z0-9.-]+\.workers\.dev' "$CONF.log" | head -1 | sed 's|^https://||') || true
  [ -n "$FLEET_DOMAIN" ] || die "部署結果裡找不到 workers.dev 網址，請看 $CONF.log"
  put __DOMAIN__ "$FLEET_DOMAIN"
  release
fi
rm -f "$CONF.log"

rand() { node -pe 'require("crypto").randomBytes(32).toString("hex")'; }
HOOK=$(rand)
[ -n "$DASH" ] || [ -s "$KEYFILE" ] || rand > "$KEYFILE"
# webhook 不在這裡設：新網址 Telegram 常常還查不到。使用者在面板按「綁定 Telegram」時才接
# 密鑰最後一次寫入：寫成功就代表裝完
HOOK=$HOOK T=$TG_BOT_TOKEN F=$KEYFILE D=$DASH node -e '
  const c = require("crypto"), e = process.env;
  const own = e.D ? {} : { MCP_TOKEN_SHA256: c.createHash("sha256").update(require("fs").readFileSync(e.F, "utf8").trim()).digest("hex"), TG_BOT_TOKEN: e.T };
  const signing = c.generateKeyPairSync("ed25519").privateKey.export({ format: "der", type: "pkcs8" }).toString("base64");
  process.stdout.write(JSON.stringify({ ...own, SIGNING_KEY: signing, TG_WEBHOOK_SECRET: e.HOOK }));
' | wr secret bulk -c "$CONF"

echo "等網域生效…"
UP=
for _ in $(seq 18); do
  if curl -fsS -m 8 "https://$FLEET_DOMAIN/healthz" >/dev/null 2>&1; then UP=1; break; fi
  sleep 10
done
[ -n "$UP" ] && echo "安裝完成，網站已可連線" || echo "已部署，但網域還連不上。憑證可能要再等幾分鐘，之後打開 https://$FLEET_DOMAIN/healthz 確認"
if [ -n "$DASH" ]; then cat <<END

還差最後一步，請使用者自己在瀏覽器做：
1. 打開 https://dash.cloudflare.com → Workers & Pages → $FLEET_NAME → Settings → Variables and Secrets
2. 新增兩個，類型都選 Secret，然後按 Deploy：
   TG_BOT_TOKEN = 專用 Telegram bot 的 token
   MCP_TOKEN    = 自己用密碼管理器產生的主密鑰，至少 24 個字，要存好
3. 打開 https://$FLEET_DOMAIN/panel，用 MCP_TOKEN 登入，按「綁定 Telegram」，再按 bot 的「開始」

請保留 $CONF，更新時要用；這台機器會被回收的話，請先把它交給使用者保存（裡面沒有密鑰）。
END
exit
fi
cat <<END

接著打開 https://$FLEET_DOMAIN/panel，用主密鑰登入，按「綁定 Telegram」，再按 bot 的「開始」。沒綁定就不能核准操作。
主密鑰在這個資料夾的 $KEYFILE。請使用者自己打開，存進密碼管理器後刪掉那個檔案，setup.env 也可以刪。
請保留 $CONF，更新時要用。
END
