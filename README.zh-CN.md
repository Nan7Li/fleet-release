# fleet

[English](README.md)｜简体中文｜[繁體中文](README.zh-TW.md)

让 AI 管理你的 VPS：记得每台机器是什么、改过什么、踩过哪些坑；危险操作先传到你的 Telegram，你按批准才执行。

通过 MCP 连接 Claude、Codex、Gemini CLI 等工具。整套装在**你自己的 Cloudflare 账号**，作者碰不到你的机器和数据。

> 免费使用，但不是开源软件。这里只提供编译后的文件，条款见 [LICENSE](LICENSE)。

## 安装：跟 AI 说一句话

在 Claude Code、Codex 等能执行命令的 AI 里说：

```
帮我部署 https://github.com/Nan7Li/fleet-release
```

AI 会做完大部分的事，需要你时会一步一步带你：登录 Cloudflare、建一个 Telegram bot、填两个密钥、按一下绑定。不用懂程序，也不需要先买域名。

**密钥不要贴到对话里**，AI 也不该向你要。

> 给 AI：请先读 [AGENTS.md](AGENTS.md)，照里面的步骤做，用用户的语言回复。

## 能做什么

- **一份机器信息**：用途、线路、到期日、服务与对外的端口，每个 AI 看到的都一样
- **操作**：执行命令、改设置（失败自动恢复）、传文件、多台一起做
- **批准**：会改东西的操作要你在 Telegram 按批准，也可以限时免审批；`/lockdown` 一键锁定
- **线路学习**：记住每条路通不通、快不快、效果好不好，试过不行的不会重试
- **经验与纠正**：你纠正过的事排在最前面，AI 动手前一定会看到
- **告警**：离线、快到期、有没写日志的变动，都会通知你

## 需要准备

- Cloudflare 账号。域名可有可无，见下方“没有域名”
- 一个专用的 Telegram bot（找 @BotFather 创建）
- 能执行命令的 AI：跑在你的电脑上（macOS、Linux 或 WSL），或跑在云端都可以，要有 Node.js 22 以上
- 被管理的机器：x86_64 Linux，用 systemd 或 OpenRC（Debian、Ubuntu、Alpine 等）。目前不支持 ARM

## 语言

面板、Telegram 消息、工具说明与错误消息都有繁体中文、简体中文和英文。安装时选一种；之后要换，在 `setup.env` 写 `FLEET_LANG=zh-CN`（或 `zh-TW`、`en`），再执行 `./setup.sh update`。机器上的 agent 重新执行一次下方的更新命令后才会换。你自己写的机器信息与日志不会被翻译。

## 没有域名

`FLEET_DOMAIN` 留空就好，会用 Cloudflare 免费的网址，例如 `https://fleet.你的账号.workers.dev`，功能一样。第一次用 Workers 的账号，请先到 Cloudflare 后台打开一次 Workers 页面。

- `workers.dev` 在中国大陆通常连不上。你的电脑或要管理的机器在那里，请用自己的域名。
- 之后要换成自己的域名，每台机器的 agent 都要重新接一次。打算长期用的话，建议一开始就用自己的域名。

## 自己装

```sh
git clone https://github.com/Nan7Li/fleet-release && cd fleet-release
npx wrangler login
./setup.sh
```

照提示填就好，中途失败可以直接重跑。主密钥会存在 `master-key.txt`，请存进密码管理器后删掉那个文件。

## 接上 AI

打开 `https://你的域名/panel`，用主密钥登录。先按“绑定 Telegram”，再按 bot 的“开始”，之后批准与告警都会传给你；然后替每个 AI 各产生一把密钥，页面会给填好的设置。claude.ai 则是添加自定义连接器，填 `https://你的域名/mcp`。

接好后对 AI 说：“帮我把一台新机器加进 fleet”，它会给你一行命令，贴到机器上用 root 执行。

## 更新

在原本的文件夹执行 `git pull`，再执行 `./setup.sh update`（要保留 `wrangler.local.jsonc`）。机器上的 agent 用这行更新：

```sh
curl -fsSL https://你的域名/install.sh | sh
```

0.6.0 以前的 agent 可以照常用，但更新之前，读 `/var/log` 的文件每次都要你批准。

## Telegram 命令

`/mcp` 连接方式、`/auto` 限时免审批、`/off` 结束免审批、`/learn` 开关线路自动测试、`/lockdown` 紧急锁定、`/unlock` 解除

## 手机遗失

登录面板、授权 AI、改绑 Telegram 都要你在 Telegram 按同意，所以光有主密钥接管不了。进不去原本的 Telegram 账号时：

1. 到 Cloudflare 后台打开这个 Worker → Settings → Variables and Secrets，添加 `RECOVERY_MODE`，值填 `on`（类型选 Secret），按 Deploy。
2. 登录面板，绑定新的 Telegram 账号。
3. **立刻删掉 `RECOVERY_MODE`。** 开着的时候，只要有主密钥就能登录。

请替 Cloudflare 账号开启两步骤验证：控制那个账号的人就能控制 fleet。

## 安全须知

- 怀疑主密钥外流时，到 Cloudflare 后台换掉 `MCP_TOKEN`，所有面板与 OAuth 登录会立刻失效。
- 超过 90 天没用的 agent 密钥会自动停用。
- 太长的批准会附上全文文件，请看完再批准；看不见的字元会显示成 `⟨U+202E⟩` 这样。
- agent 以 root 执行，拿到主密钥的人等于能发出操作。请妥善保管，平常只用面板发的密钥。
- 判断哪些操作免审批、隐藏输出里的密码，靠的是文本比对，不是沙箱。批准前请看清楚内容。
- 不要把密码或私钥写进机器信息。

## 移除

机器上：`curl -fsSL https://你的域名/install.sh | sh -s -- --uninstall`

再到 Cloudflare 后台删除 Worker、D1 数据库与 KV。
