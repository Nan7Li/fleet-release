#!/usr/bin/env bash
# fleet install and update. Needs Node.js 22+, curl, and npx wrangler login done first.
#   ./setup.sh check     check only, creates nothing
#   ./setup.sh           install; if it fails halfway, run it again to continue
#   ./setup.sh update    update after getting new files; keeps secrets and data
# When the files are not on the user's own computer (cloud AI), set FLEET_SECRETS=dashboard in setup.env:
# the user then enters the bot token and master key in the Cloudflare dashboard, not on this machine.
# Called by the top-level setup.sh for the chosen language. Do not run directly.
# Settings go in setup.env; missing ones are asked for in a terminal.
set -euo pipefail
cd "$(dirname "$0")/../.."
FLEET_LANG=en
umask 077
die() { echo "Error: $*" >&2; exit 1; }
wr() { npx --yes wrangler@4 "$@"; }
CONF=wrangler.local.jsonc KEYFILE=master-key.txt
MODE=${1:-install}
case $MODE in install|check|update) ;; *) die "Unknown argument: $MODE";; esac
command -v node >/dev/null && command -v curl >/dev/null || die "Node.js and curl are required"
[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ] || die "Node.js 22 or newer is required"

# Read known fields only; never execute the file
FLEET_NAME= FLEET_DOMAIN= TG_BOT_TOKEN= FLEET_SECRETS= FLEET_CRON=
if [ -f setup.env ]; then
  chmod 600 setup.env # may contain the bot token
  while IFS='=' read -r k v || [ -n "$k" ]; do
    v=${v%$'\r'}; v=${v#\"}; v=${v%\"}
    case $k in
      FLEET_NAME|FLEET_DOMAIN|TG_BOT_TOKEN|FLEET_SECRETS|FLEET_CRON) printf -v "$k" %s "$v";;
      CLOUDFLARE_ACCOUNT_ID) [ -z "$v" ] || export CLOUDFLARE_ACCOUNT_ID=$v;;
    esac
  done < setup.env
fi

case $FLEET_CRON in ""|on|off) ;; *) die "FLEET_CRON must be empty, on or off";; esac

put() { # replace a placeholder in CONF
  F=$CONF K=$1 V=$2 node -e 'const fs=require("fs"),e=process.env;fs.writeFileSync(e.F,fs.readFileSync(e.F,"utf8").split(e.K).join(e.V))'
}
field() { sed -n "$1" "$CONF" | head -1; }
release() {
  wr d1 execute "$FLEET_NAME" --remote --yes --file schema.sql -c "$CONF"
  # Keep the previous choice unless set; it is stored in CONF, so losing setup.env does not change it
  if [ -z "$FLEET_CRON" ] && grep -qE '"crons": *\[ *\]' "$CONF"; then FLEET_CRON=off; fi
  local crons='["*/5 * * * *"]'; [ "$FLEET_CRON" != off ] || crons='[]'
  F=$CONF V=$crons L=lang/$FLEET_LANG node -e '
    const fs = require("fs"), e = process.env; let s = fs.readFileSync(e.F, "utf8"); const re = /"crons": *\[[^\]]*\]/;
    if (!re.test(s)) { console.error("Error: " + e.F + " has no triggers setting. Restore it from wrangler.template.jsonc"); process.exit(1); }
    s = s.replace(re, () => "\"crons\": " + e.V);
    // Language = which Worker and install files to use; paths from older installs are fixed here too
    for (const [k, v] of [["main", e.L + "/worker.js"], ["directory", "./" + e.L + "/public"]]) {
      const m = new RegExp("\"" + k + "\": *\"[^\"]*\"");
      if (!m.test(s)) { console.error("Error: " + e.F + " has no " + k + " setting. Restore it from wrangler.template.jsonc"); process.exit(1); }
      s = s.replace(m, () => "\"" + k + "\": \"" + v + "\"");
    }
    fs.writeFileSync(e.F, s);'
  if wr deploy -c "$CONF" 2>&1 | tee "$CONF.log"; then
    [ "$FLEET_CRON" != off ] || echo "Note: no cron trigger, so offline and expiry alerts, scheduled inventory and automatic link tests will not run. When a trigger is free, set FLEET_CRON=on in setup.env and run ./setup.sh update"
    return
  fi
  if grep -qiE '(limit|exceed|maximum).*cron|cron.*(limit|exceed|maximum)' "$CONF.log"; then
    die "This Cloudflare account has no cron triggers left. The user must choose: delete an unused cron trigger in the dashboard (or upgrade to a paid plan) and run again; or set FLEET_CRON=off in setup.env to install now, without offline and expiry alerts, scheduled inventory or automatic link tests"
  fi
  die "Deployment failed. Without your own domain, first open the Workers page in the Cloudflare dashboard once so it creates your workers.dev address, then run again"
}
# Signing key present = installed. If unknown, stop; do not assume it is missing: replacing the key disconnects every machine
installed() {
  local list; list=$(wr secret list -c "$CONF" 2>&1) || {
    case $list in *10007*|*"does not exist"*|*"not found"*) return 1;; esac
    die "Cannot check the current install state. Try again later: $list"
  }
  case $list in *SIGNING_KEY*) return 0;; *) return 1;; esac
}

if [ -s "$CONF" ]; then
  FLEET_NAME=$(field 's/^  "name": "\(.*\)",$/\1/p')
  FLEET_DOMAIN=$(field 's|.*"PUBLIC_URL": "https://\(.*\)".*|\1|p')
  [ "$FLEET_DOMAIN" != __DOMAIN__ ] || FLEET_DOMAIN=
fi
if [ "$MODE" = update ]; then
  [ -s "$CONF" ] || die "$CONF not found. Put the file created during install back in this folder"
  release; echo "Update complete"; exit
fi

ask() { # variable, prompt, default, hidden
  [ -z "${!1}" ] || return 0
  if [ -t 0 ]; then
    local a; if [ -n "${4:-}" ]; then read -rsp "$2: " a; echo; else read -rp "$2${3:+ [$3]}: " a; fi
    printf -v "$1" %s "${a:-$3}"
  elif [ -n "$3" ]; then printf -v "$1" %s "$3"
  else MISSING="${MISSING:-} $1"; fi
}
MISSING=
ask FLEET_NAME "Worker name" fleet
if [ -t 0 ] && [ ! -s "$CONF" ] && [ -z "$FLEET_DOMAIN" ]; then
  read -rp "Domain (already in your Cloudflare account, e.g. fleet.example.com; press Enter to use a free workers.dev address): " FLEET_DOMAIN
fi
case $FLEET_SECRETS in ""|dashboard) ;; *) die "FLEET_SECRETS must be empty or dashboard";; esac
DASH=; [ -z "$FLEET_SECRETS" ] || DASH=1
[ -z "$DASH" ] || [ -z "$TG_BOT_TOKEN" ] || die "With FLEET_SECRETS=dashboard, do not put TG_BOT_TOKEN in setup.env. Remove it"
[ -n "$DASH" ] || ask TG_BOT_TOKEN "Token of a separate Telegram bot (create it with @BotFather)" "" hide
[ -z "$MISSING" ] || die "Missing in setup.env:$MISSING"
[[ $FLEET_NAME =~ ^[a-z0-9][a-z0-9-]{0,50}$ ]] || die "FLEET_NAME may only use lowercase letters, digits and -"
[ -z "$FLEET_DOMAIN" ] || [[ $FLEET_DOMAIN =~ ^[a-z0-9.-]+\.[a-z]{2,}$ ]] || die "Invalid FLEET_DOMAIN. Enter only the domain, without https://"
[ -n "$DASH" ] || [[ $TG_BOT_TOKEN =~ ^[0-9]+:[A-Za-z0-9_-]+$ ]] || die "Invalid TG_BOT_TOKEN format"

WHO=$(wr whoami 2>&1) || die "Not signed in to Cloudflare. Run npx wrangler login first"
case $WHO in *"not authenticated"*) die "Not signed in to Cloudflare. Run npx wrangler login first";; esac
# pass the token by stdin so it is not visible in process arguments
tg() { printf 'url = "https://api.telegram.org/bot%s/%s"\n' "$TG_BOT_TOKEN" "$1" | curl -fsS -m 20 -K - "${@:2}"; }
if [ -z "$DASH" ]; then
HOOKED=$(tg getWebhookInfo | node -pe 'JSON.parse(require("fs").readFileSync(0)).result.url') || die "TG_BOT_TOKEN is invalid, or Telegram cannot be reached"
[ -z "$HOOKED" ] || [ "$HOOKED" = "https://$FLEET_DOMAIN/tg/webhook" ] || die "This bot already has another webhook. Use a separate bot"
fi
if [ ! -s "$CONF" ]; then
  if wr deployments list --name "$FLEET_NAME" >/dev/null 2>&1; then die "The account already has a Worker named $FLEET_NAME. Change FLEET_NAME to avoid overwriting it"; fi
elif installed; then
  die "Already installed. To update, use ./setup.sh update"
fi
if [ "$MODE" = check ]; then
  WHERE="a free workers.dev address (the full address is known after deployment)"; [ -z "$FLEET_DOMAIN" ] || WHERE="https://$FLEET_DOMAIN"
  echo "Check passed. This will install the Worker \"$FLEET_NAME\" at $WHERE and create a D1 database of the same name and a KV namespace \"$FLEET_NAME-oauth\""
  exit
fi

[ -s "$CONF" ] || { cp wrangler.template.jsonc "$CONF"; put __NAME__ "$FLEET_NAME"
  # Rate limit ids are shared across the account; each install gets its own set
  BASE=$(node -p 'require("crypto").randomInt(1000, 200000000)')
  for i in 1 2 3 4; do put "\"710$i\"" "\"$BASE$i\""; done
  if [ -n "$FLEET_DOMAIN" ]; then put __DOMAIN__ "$FLEET_DOMAIN"
  else put '"workers_dev": false' '"workers_dev": true'; put '  "routes": [{ "pattern": "__DOMAIN__", "custom_domain": true }],
' ''; fi
}
if grep -q __D1_ID__ "$CONF"; then
  echo "Creating D1…"
  OUT=$(wr d1 create "$FLEET_NAME" 2>&1) || die "Creating D1 failed: $OUT"
  ID=$(grep -oE '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' <<<"$OUT" | head -1) || true
  [ -n "$ID" ] || die "Unexpected D1 response: $OUT"
  put __D1_ID__ "$ID"
fi
if grep -q __KV_ID__ "$CONF"; then
  echo "Creating KV…"
  OUT=$(wr kv namespace create "$FLEET_NAME-oauth" 2>&1) || die "Creating KV failed: $OUT"
  ID=$(grep -oE '[0-9a-f]{32}' <<<"$OUT" | head -1) || true
  [ -n "$ID" ] || die "Unexpected KV response: $OUT"
  put __KV_ID__ "$ID"
fi
release
if [ -z "$FLEET_DOMAIN" ]; then
  # The address is known only after deployment; save it and deploy again
  FLEET_DOMAIN=$(grep -oE 'https://[a-z0-9.-]+\.workers\.dev' "$CONF.log" | head -1 | sed 's|^https://||') || true
  [ -n "$FLEET_DOMAIN" ] || die "No workers.dev address in the deployment output. See $CONF.log"
  put __DOMAIN__ "$FLEET_DOMAIN"
  release
fi
rm -f "$CONF.log"

rand() { node -pe 'require("crypto").randomBytes(32).toString("hex")'; }
HOOK=$(rand)
[ -n "$DASH" ] || [ -s "$KEYFILE" ] || rand > "$KEYFILE"
# The webhook is not set here: Telegram often cannot find a new address yet. It is set when the user presses "Connect Telegram" in the panel
# Secrets are written last, in one go: success means installed
HOOK=$HOOK T=$TG_BOT_TOKEN F=$KEYFILE D=$DASH node -e '
  const c = require("crypto"), e = process.env;
  const own = e.D ? {} : { MCP_TOKEN_SHA256: c.createHash("sha256").update(require("fs").readFileSync(e.F, "utf8").trim()).digest("hex"), TG_BOT_TOKEN: e.T };
  const signing = c.generateKeyPairSync("ed25519").privateKey.export({ format: "der", type: "pkcs8" }).toString("base64");
  process.stdout.write(JSON.stringify({ ...own, SIGNING_KEY: signing, TG_WEBHOOK_SECRET: e.HOOK }));
' | wr secret bulk -c "$CONF"

echo "Waiting for the address to work…"
UP=
for _ in $(seq 18); do
  if curl -fsS -m 8 "https://$FLEET_DOMAIN/healthz" >/dev/null 2>&1; then UP=1; break; fi
  sleep 10
done
[ -n "$UP" ] && echo "Installed. The site is reachable" || echo "Deployed, but the address is not reachable yet. The certificate may need a few more minutes; then open https://$FLEET_DOMAIN/healthz to check"
if [ -n "$DASH" ]; then cat <<END

One last step, which the user must do in a browser:
1. Open https://dash.cloudflare.com → Workers & Pages → $FLEET_NAME → Settings → Variables and Secrets
2. Add these two, both with type Secret, then press Deploy:
   TG_BOT_TOKEN = the token of the separate Telegram bot
   MCP_TOKEN    = a master key you generate in a password manager, at least 24 characters; keep it safe
3. Open https://$FLEET_DOMAIN/panel, sign in with MCP_TOKEN, press "Connect Telegram", then press "Start" in the bot

Keep $CONF, it is needed for updates. If this machine will be recycled, give the file to the user to save first (it contains no secrets).
END
exit
fi
cat <<END

Next, open https://$FLEET_DOMAIN/panel, sign in with the master key, press "Connect Telegram", then press "Start" in the bot. Operations cannot be approved until this is done.
The master key is in $KEYFILE in this folder. The user should open it, save it in a password manager and then delete the file. setup.env can be deleted too.
Keep $CONF, it is needed for updates.
END
