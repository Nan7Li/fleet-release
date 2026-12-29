# fleet

English | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md)

Let AI manage your servers. fleet remembers what each machine is, what was changed and what went wrong before. Risky operations go to your Telegram first and run only after you approve them.

It connects to Claude, Codex, Gemini CLI and other tools over MCP. Everything is installed in **your own Cloudflare account**; the author has no access to your machines or data.

> Free to use, but not open source. This repository contains compiled files only. See [LICENSE](LICENSE).

## Install: tell your AI one sentence

In Claude Code, Codex or any AI that can run commands, say:

```
Deploy https://github.com/Nan7Li/fleet-release for me
```

The AI does most of the work and guides you one step at a time when it needs you: sign in to Cloudflare, create a Telegram bot, enter two secrets, press a button to connect. No programming needed, and no domain to buy first.

**Never paste secrets into the chat.** The AI should not ask for them either.

> For AI: read [AGENTS.md](AGENTS.md) first and follow it. Reply in the user's language.

## What it does

- **One record per machine**: purpose, links, expiry date, services and public ports, the same for every AI
- **Operations**: run commands, change config (restored automatically on failure), transfer files, work on several machines at once
- **Approval**: anything that makes changes needs your approval in Telegram; you can also allow a limited time without asking. `/lockdown` stops everything
- **Route learning**: remembers which routes work, how fast and how good they are, so failed ones are not tried again
- **Lessons and corrections**: what you corrected comes first, and the AI sees it before it acts
- **Alerts**: machines going offline, upcoming expiry, and changes nobody logged

## What you need

- A Cloudflare account. A domain is optional, see "No domain"
- A separate Telegram bot (create it with @BotFather)
- An AI that can run commands, on your computer (macOS, Linux or WSL) or in the cloud, with Node.js 22 or newer
- Machines to manage: x86_64 Linux with systemd or OpenRC (Debian, Ubuntu, Alpine and others). ARM is not supported yet

## Language

The panel, Telegram messages, tool descriptions and errors are available in English, Simplified Chinese and Traditional Chinese. Choose one when installing. To switch later, set `FLEET_LANG=en` (or `zh-CN`, `zh-TW`) in `setup.env` and run `./setup.sh update`. The agent on each machine switches after you run the agent update command below. Machine notes and logs you wrote are not translated. Times are shown in UTC+8.

## No domain

Leave `FLEET_DOMAIN` empty to use a free Cloudflare address such as `https://fleet.your-account.workers.dev`. Everything works the same. If the account has never used Workers, open the Workers page in the Cloudflare dashboard once first.

- `workers.dev` is usually blocked in mainland China. If your computer or machines are there, use your own domain.
- Moving to your own domain later means reconnecting the agent on every machine. For long-term use, start with your own domain.

## Install it yourself

```sh
git clone https://github.com/Nan7Li/fleet-release && cd fleet-release
npx wrangler login
./setup.sh
```

Follow the prompts. If it fails halfway, run it again. The master key is saved in `master-key.txt`; store it in a password manager, then delete the file.

## Connect your AI

Open `https://your-domain/panel` and sign in with the master key. Press "Connect Telegram", then "Start" in the bot; approvals and alerts will arrive there. Then create a separate key for each AI, and the page shows ready-made settings. For claude.ai, add a custom connector with `https://your-domain/mcp`.

Once connected, tell the AI: "Add a new machine to fleet". It gives you one command to run as root on that machine.

## Update

In the original folder run `git pull`, then `./setup.sh update` (keep `wrangler.local.jsonc`). Update the agent on each machine with:

```sh
curl -fsSL https://your-domain/install.sh | sh
```

Agents older than 0.6.0 keep working, but every read in `/var/log` asks for your approval until you update them.

## Telegram commands

`/mcp` how to connect, `/auto` timed auto-approval, `/off` end auto-approval, `/learn` automatic link tests on or off, `/lockdown` emergency lockdown, `/unlock` lift it

## Lost your phone

Signing in to the panel, authorizing an AI and changing the Telegram account all need your confirmation in Telegram, so a leaked master key is not enough to take over. If you cannot access the old Telegram account:

1. In the Cloudflare dashboard, open the Worker → Settings → Variables and Secrets, add `RECOVERY_MODE` = `on` (type Secret) and press Deploy.
2. Sign in to the panel and connect the new Telegram account.
3. **Delete `RECOVERY_MODE` right away.** While it is on, the master key alone is enough.

Turn on two-factor authentication for your Cloudflare account: whoever controls it controls fleet.

## Security notes

- If you suspect the master key leaked, replace `MCP_TOKEN` in the Cloudflare dashboard. All panel and OAuth sign-ins end at once.
- Agent keys unused for 90 days are disabled automatically.
- Long approval requests come with the full text as a file. Read it before you approve; hidden characters are shown like `⟨U+202E⟩`.
- The agent runs as root, so anyone with the master key can send operations. Keep it safe and use panel keys day to day.
- Deciding what needs no approval and masking passwords in output rely on text matching, not a sandbox. Read each request before you approve it.
- Do not write passwords or private keys into machine records.

## Remove

On the machine: `curl -fsSL https://your-domain/install.sh | sh -s -- --uninstall`

Then delete the Worker, D1 database and KV namespace in the Cloudflare dashboard.
