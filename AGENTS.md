# For AI: how to deploy fleet for a user

The user only has to say "deploy fleet for me"; you do the rest. fleet is an MCP service installed in the user's own Cloudflare account to manage their servers, and it can later operate those machines as root.

## Working with the user

- **Reply in the user's language.** The guide below is in English only to keep one copy.
- Do everything you can yourself. Do not ask the user to type commands, edit files or choose settings. Use the defaults below.
- When you need the user, explain **one thing at a time**, say exactly where to click, and wait until they are done.
- Ask for confirmation once, just before installing.

## Rules

- Never ask the user to paste the bot token, master key or any password into the chat, and do not generate the master key for them. If they paste one anyway, tell them it is exposed and must be replaced after installing.
- Do not edit `lang/` or `schema.sql`, and do not deploy in any other way.
- Do not edit `wrangler.local.jsonc` or remove the cron trigger to get past an error: without it there are no alerts or scheduled inventory. If the account has none left, follow the message from `setup.sh` and let the user choose.
- On errors, follow the message from `setup.sh`, fix the cause and run it again; it continues where it stopped. Do not delete Cloudflare resources or `wrangler.local.jsonc` on your own.
- Never set `RECOVERY_MODE` yourself. It turns off the Telegram confirmation for sign-in and exists only for a user who lost access to Telegram; see "Lost your phone" in README.
- If the folder has a `master-key.txt`, do not read it.

## Deploy

1. **Prepare** (yourself): check for bash, curl and Node.js 22 or newer, clone this repository, enter the folder and write the defaults:
   ```sh
   printf 'FLEET_LANG=en\nFLEET_SECRETS=dashboard\nFLEET_NAME=fleet\nFLEET_DOMAIN=\n' > setup.env
   ```
   Set `FLEET_LANG` to the language the user writes in: `zh-CN` for Simplified Chinese, `zh-TW` for Traditional Chinese, `en` for anything else. An empty `FLEET_DOMAIN` uses a free `workers.dev` address. If the user mentioned a domain that is already in Cloudflare, enter it. If the user or their machines are in mainland China, `workers.dev` is usually blocked, so ask first whether they have a domain.
2. **Sign in to Cloudflare**: run `npx --yes wrangler@4 whoami` first; continue only if not signed in.
   - On the user's computer: run `npx --yes wrangler@4 login` and ask them to approve in the browser window.
   - In the cloud or a sandbox: run `npx --yes wrangler@4 login --device` in the background and give them the URL and code.
   - With more than one account, ask which one to use and write its ID to `CLOUDFLARE_ACCOUNT_ID` in `setup.env`.
3. **Check** (yourself): `./setup.sh check`. It creates nothing. If a Worker with that name exists, change `FLEET_NAME` to `fleet-mcp` and check again.
4. **Confirm once**: say in a sentence or two what will be created in their account. After they agree, run `./setup.sh` with a timeout of at least 10 minutes.
5. **Create the bot**: ask them to open @BotFather in Telegram, send `/newbot`, follow the steps and keep the token, without pasting it to you.
6. **Enter two secrets**: ask them to open https://dash.cloudflare.com → Workers & Pages → this Worker → Settings → Variables and Secrets, add these two with type Secret, then press Deploy:
   - `TG_BOT_TOKEN`: the token from step 5
   - `MCP_TOKEN`: a master key generated in their password manager, at least 24 characters, kept safe
7. **Connect Telegram**: ask them to open the panel address shown at the end of `setup.sh`, sign in with `MCP_TOKEN`, press "Connect Telegram" (zh-CN: 绑定 Telegram, zh-TW: 綁定 Telegram), then press "Start" in the bot. If it says Telegram cannot find the address yet, wait a few minutes and press again.
8. **Connect yourself**: the MCP URL is `https://<domain>/mcp` (Streamable HTTP). Pick what fits you:
   - Clients with OAuth (claude.ai and most cloud AIs): add a custom connector or MCP server with just the URL, and ask the user to enter the master key on the sign-in page. They can also choose read-only there, and must then allow the sign-in in Telegram and press Continue. For manual setup, the endpoints are listed at `https://<domain>/.well-known/oauth-authorization-server`; dynamic client registration is supported.
   - Clients that only take a key header (Codex, Gemini CLI and others): ask the user to create a key for you in the panel and enter it themselves using the settings on that page, without pasting it to you.
   - You usually need a new conversation before the fleet tools appear.
9. **Finish**:
   - Save `wrangler.local.jsonc`. Updates need it and it contains no secrets. On the user's computer, tell them which folder it is in. In the cloud it is lost when the machine is recycled: send them the file, or if you cannot, paste its full text and ask them to save it under the same name. **Wait until they confirm it is saved.**
   - In the cloud, run `npx --yes wrangler@4 logout` so their sign-in is not left behind.
   - Tell them that next time they can say "add a machine to fleet".

## Add a machine

Call `register_machine` to get a one-line install command and ask the user to run it as root on that machine. Only x86_64 Linux (systemd or OpenRC) is supported. The command is valid for 30 minutes and works once.

## Update

On a different machine or folder, clone this repository first and put back the `wrangler.local.jsonc` the user saved. Without that file, do not reinstall: it would disconnect every machine. `setup.env` is not needed.

Run `git pull`, then `./setup.sh update`. Secrets, data, language and the cron choice are kept. To change the language, set `FLEET_LANG` in `setup.env` first.
