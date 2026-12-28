#!/usr/bin/env bash
# fleet 安装与更新。需要 Node.js 22 以上、curl，以及已执行过 npx wrangler login。
#   ./setup.sh check     只检查，不创建任何东西
#   ./setup.sh           安装；中途失败可以直接重跑，会从断掉的地方接着做
#   ./setup.sh update    换成新版文件后更新，不碰密钥与数据
# 文件不在用户自己的电脑上（云端 AI）时，在 setup.env 写 FLEET_SECRETS=dashboard：
# bot token 与主密钥改由用户在 Cloudflare 后台填，不经过这台机器。
# 由最外层的 setup.sh 依语言调用，不要直接执行。
# 设置写在 setup.env；没写的，在终端里会逐项询问。
set -euo pipefail
cd "$(dirname "$0")/../.."
FLEET_LANG=zh-CN
umask 077
die() { echo "错误：$*" >&2; exit 1; }
wr() { npx --yes wrangler@4 "$@"; }
CONF=wrangler.local.jsonc KEYFILE=master-key.txt
MODE=${1:-install}
case $MODE in install|check|update) ;; *) die "不认得的参数：$MODE";; esac
command -v node >/dev/null && command -v curl >/dev/null || die "需要 Node.js 与 curl"
[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ] || die "Node.js 要 22 以上"

# 只读认得的字段，不执行文件内容
FLEET_NAME= FLEET_DOMAIN= TG_BOT_TOKEN= FLEET_SECRETS= FLEET_CRON=
if [ -f setup.env ]; then
  chmod 600 setup.env # 里面可能有 bot token
  while IFS='=' read -r k v || [ -n "$k" ]; do
    v=${v%$'\r'}; v=${v#\"}; v=${v%\"}
    case $k in
      FLEET_NAME|FLEET_DOMAIN|TG_BOT_TOKEN|FLEET_SECRETS|FLEET_CRON) printf -v "$k" %s "$v";;
      CLOUDFLARE_ACCOUNT_ID) [ -z "$v" ] || export CLOUDFLARE_ACCOUNT_ID=$v;;
    esac
  done < setup.env
fi

case $FLEET_CRON in ""|on|off) ;; *) die "FLEET_CRON 只能留空，或填 on、off";; esac

put() { # 把 CONF 里的占位符换成值
  F=$CONF K=$1 V=$2 node -e 'const fs=require("fs"),e=process.env;fs.writeFileSync(e.F,fs.readFileSync(e.F,"utf8").split(e.K).join(e.V))'
}
field() { sed -n "$1" "$CONF" | head -1; }
release() {
  wr d1 execute "$FLEET_NAME" --remote --yes --file schema.sql -c "$CONF"
  # 没指定就沿用上次的选择；它记在 CONF 里，setup.env 不见了也不会变
  if [ -z "$FLEET_CRON" ] && grep -qE '"crons": *\[ *\]' "$CONF"; then FLEET_CRON=off; fi
  local crons='["*/5 * * * *"]'; [ "$FLEET_CRON" != off ] || crons='[]'
  F=$CONF V=$crons L=lang/$FLEET_LANG node -e '
    const fs = require("fs"), e = process.env; let s = fs.readFileSync(e.F, "utf8"); const re = /"crons": *\[[^\]]*\]/;
    if (!re.test(s)) { console.error("错误：" + e.F + " 少了 triggers 设置，请照 wrangler.template.jsonc 补回"); process.exit(1); }
    s = s.replace(re, () => "\"crons\": " + e.V);
    // 语言 = 用哪一份 Worker 与安装文件；旧版安装的路径也在这里换掉
    for (const [k, v] of [["main", e.L + "/worker.js"], ["directory", "./" + e.L + "/public"]]) {
      const m = new RegExp("\"" + k + "\": *\"[^\"]*\"");
      if (!m.test(s)) { console.error("错误：" + e.F + " 少了 " + k + " 设置，请照 wrangler.template.jsonc 补回"); process.exit(1); }
      s = s.replace(m, () => "\"" + k + "\": \"" + v + "\"");
    }
    fs.writeFileSync(e.F, s);'
  if wr deploy -c "$CONF" 2>&1 | tee "$CONF.log"; then
    [ "$FLEET_CRON" != off ] || echo "注意：没有定时任务，离线与到期告警、定时盘点、线路自动测试都不会运作。有额度后在 setup.env 写 FLEET_CRON=on，再跑 ./setup.sh update"
    return
  fi
  if grep -qiE '(limit|exceed|maximum).*cron|cron.*(limit|exceed|maximum)' "$CONF.log"; then
    die "这个 Cloudflare 账号的 cron 定时任务已用完。请用户选一个：到后台删掉不用的 cron（或升级付费方案）再重跑；或在 setup.env 写 FLEET_CRON=off 先装，但离线与到期告警、定时盘点、线路自动测试都不会运作"
  fi
  die "部署失败。没有自己的域名时，请先到 Cloudflare 后台打开一次 Workers 页面，让它创建 workers.dev 网址，再重跑"
}
# 有签名密钥 = 装完了。查不到要停下来，不能当成没装：换掉密钥会让所有机器断线
installed() {
  local list; list=$(wr secret list -c "$CONF" 2>&1) || {
    case $list in *10007*|*"does not exist"*|*"not found"*) return 1;; esac
    die "查不到目前的安装状态，稍后再试：$list"
  }
  case $list in *SIGNING_KEY*) return 0;; *) return 1;; esac
}

if [ -s "$CONF" ]; then
  FLEET_NAME=$(field 's/^  "name": "\(.*\)",$/\1/p')
  FLEET_DOMAIN=$(field 's|.*"PUBLIC_URL": "https://\(.*\)".*|\1|p')
  [ "$FLEET_DOMAIN" != __DOMAIN__ ] || FLEET_DOMAIN=
fi
if [ "$MODE" = update ]; then
  [ -s "$CONF" ] || die "找不到 $CONF，请把安装时产生的文件放回这个文件夹"
  release; echo "更新完成"; exit
fi

ask() { # 变量名、说明、默认值、是否隐藏
  [ -z "${!1}" ] || return 0
  if [ -t 0 ]; then
    local a; if [ -n "${4:-}" ]; then read -rsp "$2：" a; echo; else read -rp "$2${3:+ [$3]}：" a; fi
    printf -v "$1" %s "${a:-$3}"
  elif [ -n "$3" ]; then printf -v "$1" %s "$3"
  else MISSING="${MISSING:-} $1"; fi
}
MISSING=
ask FLEET_NAME "Worker 名称" fleet
if [ -t 0 ] && [ ! -s "$CONF" ] && [ -z "$FLEET_DOMAIN" ]; then
  read -rp "域名（已在你的 Cloudflare 账号，如 fleet.example.com；没有就按 Enter，用免费的 workers.dev）：" FLEET_DOMAIN
fi
case $FLEET_SECRETS in ""|dashboard) ;; *) die "FLEET_SECRETS 只能留空或填 dashboard";; esac
DASH=; [ -z "$FLEET_SECRETS" ] || DASH=1
[ -z "$DASH" ] || [ -z "$TG_BOT_TOKEN" ] || die "FLEET_SECRETS=dashboard 时不要在 setup.env 填 TG_BOT_TOKEN，请移除"
[ -n "$DASH" ] || ask TG_BOT_TOKEN "专用 Telegram bot 的 token（找 @BotFather 创建）" "" hide
[ -z "$MISSING" ] || die "setup.env 还没填：$MISSING"
[[ $FLEET_NAME =~ ^[a-z0-9][a-z0-9-]{0,50}$ ]] || die "FLEET_NAME 只能用小写字母、数字和 -"
[ -z "$FLEET_DOMAIN" ] || [[ $FLEET_DOMAIN =~ ^[a-z0-9.-]+\.[a-z]{2,}$ ]] || die "FLEET_DOMAIN 格式错误，只填域名，不含 https://"
[ -n "$DASH" ] || [[ $TG_BOT_TOKEN =~ ^[0-9]+:[A-Za-z0-9_-]+$ ]] || die "TG_BOT_TOKEN 格式错误"

WHO=$(wr whoami 2>&1) || die "还没登录 Cloudflare，请先执行 npx wrangler login"
case $WHO in *"not authenticated"*) die "还没登录 Cloudflare，请先执行 npx wrangler login";; esac
# token 走 stdin，不出现在进程参数里
tg() { printf 'url = "https://api.telegram.org/bot%s/%s"\n' "$TG_BOT_TOKEN" "$1" | curl -fsS -m 20 -K - "${@:2}"; }
if [ -z "$DASH" ]; then
HOOKED=$(tg getWebhookInfo | node -pe 'JSON.parse(require("fs").readFileSync(0)).result.url') || die "TG_BOT_TOKEN 无效，或连不到 Telegram"
[ -z "$HOOKED" ] || [ "$HOOKED" = "https://$FLEET_DOMAIN/tg/webhook" ] || die "这个 bot 已有别的 webhook，请换一个专用 bot"
fi
if [ ! -s "$CONF" ]; then
  if wr deployments list --name "$FLEET_NAME" >/dev/null 2>&1; then die "账号里已有名为 $FLEET_NAME 的 Worker，为避免盖掉它，请换 FLEET_NAME"; fi
elif installed; then
  die "已经安装过了。更新请用 ./setup.sh update"
fi
if [ "$MODE" = check ]; then
  WHERE="免费的 workers.dev 网址（部署后才知道完整网址）"; [ -z "$FLEET_DOMAIN" ] || WHERE="https://$FLEET_DOMAIN"
  echo "检查通过。将安装 Worker“$FLEET_NAME”到 $WHERE ，并创建同名 D1 与 KV“$FLEET_NAME-oauth”"
  exit
fi

[ -s "$CONF" ] || { cp wrangler.template.jsonc "$CONF"; put __NAME__ "$FLEET_NAME"
  # 限流编号整个账号共用，每套各取一组，才不会和另一套 fleet 算在一起
  BASE=$(node -p 'require("crypto").randomInt(1000, 200000000)')
  for i in 1 2 3 4; do put "\"710$i\"" "\"$BASE$i\""; done
  if [ -n "$FLEET_DOMAIN" ]; then put __DOMAIN__ "$FLEET_DOMAIN"
  else put '"workers_dev": false' '"workers_dev": true'; put '  "routes": [{ "pattern": "__DOMAIN__", "custom_domain": true }],
' ''; fi
}
if grep -q __D1_ID__ "$CONF"; then
  echo "创建 D1…"
  OUT=$(wr d1 create "$FLEET_NAME" 2>&1) || die "创建 D1 失败：$OUT"
  ID=$(grep -oE '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' <<<"$OUT" | head -1) || true
  [ -n "$ID" ] || die "看不懂 D1 的响应：$OUT"
  put __D1_ID__ "$ID"
fi
if grep -q __KV_ID__ "$CONF"; then
  echo "创建 KV…"
  OUT=$(wr kv namespace create "$FLEET_NAME-oauth" 2>&1) || die "创建 KV 失败：$OUT"
  ID=$(grep -oE '[0-9a-f]{32}' <<<"$OUT" | head -1) || true
  [ -n "$ID" ] || die "看不懂 KV 的响应：$OUT"
  put __KV_ID__ "$ID"
fi
release
if [ -z "$FLEET_DOMAIN" ]; then
  # 网址要部署后才知道，写进设置再部署一次
  FLEET_DOMAIN=$(grep -oE 'https://[a-z0-9.-]+\.workers\.dev' "$CONF.log" | head -1 | sed 's|^https://||') || true
  [ -n "$FLEET_DOMAIN" ] || die "部署结果里找不到 workers.dev 网址，请看 $CONF.log"
  put __DOMAIN__ "$FLEET_DOMAIN"
  release
fi
rm -f "$CONF.log"

rand() { node -pe 'require("crypto").randomBytes(32).toString("hex")'; }
HOOK=$(rand)
[ -n "$DASH" ] || [ -s "$KEYFILE" ] || rand > "$KEYFILE"
# webhook 不在这里设：新网址 Telegram 常常还查不到。用户在面板按“绑定 Telegram”时才接
# 密钥最后一次写入：写成功就代表装完
HOOK=$HOOK T=$TG_BOT_TOKEN F=$KEYFILE D=$DASH node -e '
  const c = require("crypto"), e = process.env;
  const own = e.D ? {} : { MCP_TOKEN_SHA256: c.createHash("sha256").update(require("fs").readFileSync(e.F, "utf8").trim()).digest("hex"), TG_BOT_TOKEN: e.T };
  const signing = c.generateKeyPairSync("ed25519").privateKey.export({ format: "der", type: "pkcs8" }).toString("base64");
  process.stdout.write(JSON.stringify({ ...own, SIGNING_KEY: signing, TG_WEBHOOK_SECRET: e.HOOK }));
' | wr secret bulk -c "$CONF"

echo "等域名生效…"
UP=
for _ in $(seq 18); do
  if curl -fsS -m 8 "https://$FLEET_DOMAIN/healthz" >/dev/null 2>&1; then UP=1; break; fi
  sleep 10
done
[ -n "$UP" ] && echo "安装完成，网站已可连接" || echo "已部署，但域名还连不上。证书可能要再等几分钟，之后打开 https://$FLEET_DOMAIN/healthz 确认"
if [ -n "$DASH" ]; then cat <<END

还差最后一步，请用户自己在浏览器做：
1. 打开 https://dash.cloudflare.com → Workers & Pages → $FLEET_NAME → Settings → Variables and Secrets
2. 添加两个，类型都选 Secret，然后按 Deploy：
   TG_BOT_TOKEN = 专用 Telegram bot 的 token
   MCP_TOKEN    = 自己用密码管理器产生的主密钥，至少 24 个字，要存好
3. 打开 https://$FLEET_DOMAIN/panel，用 MCP_TOKEN 登录，按“绑定 Telegram”，再按 bot 的“开始”

请保留 $CONF，更新时要用；这台机器会被回收的话，请先把它交给用户保存（里面没有密钥）。
END
exit
fi
cat <<END

接着打开 https://$FLEET_DOMAIN/panel，用主密钥登录，按“绑定 Telegram”，再按 bot 的“开始”。没绑定就不能批准操作。
主密钥在这个文件夹的 $KEYFILE。请用户自己打开，存进密码管理器后删掉那个文件，setup.env 也可以删。
请保留 $CONF，更新时要用。
END
