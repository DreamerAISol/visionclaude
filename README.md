<h1 align="center">
<pre>
<span style="color:#FF9500">██╗   ██╗██╗███████╗██╗ ██████╗ ███╗   ██╗</span>
<span style="color:#FF9500">██║   ██║██║██╔════╝██║██╔═══██╗████╗  ██║</span>
<span style="color:#CC7700">██║   ██║██║███████╗██║██║   ██║██╔██╗ ██║</span>
<span style="color:#CC7700">╚██╗ ██╔╝██║╚════██║██║██║   ██║██║╚██╗██║</span>
<span style="color:#FFB74D"> ╚████╔╝ ██║███████║██║╚██████╔╝██║ ╚████║</span>
<span style="color:#FFB74D">  ╚═══╝  ╚═╝╚══════╝╚═╝ ╚═════╝ ╚═╝  ╚═══╝</span>

<span style="color:#FF9500"> ██████╗██╗      █████╗ ██╗   ██╗██████╗ ███████╗</span>
<span style="color:#FF9500">██╔════╝██║     ██╔══██╗██║   ██║██╔══██╗██╔════╝</span>
<span style="color:#CC7700">██║     ██║     ███████║██║   ██║██║  ██║█████╗  </span>
<span style="color:#CC7700">██║     ██║     ██╔══██║██║   ██║██║  ██║██╔══╝  </span>
<span style="color:#FFB74D">╚██████╗███████╗██║  ██║╚██████╔╝██████╔╝███████╗</span>
<span style="color:#FFB74D"> ╚═════╝╚══════╝╚═╝  ╚═╝ ╚═════╝ ╚═════╝ ╚══════╝</span>
</pre>
</h1>

<p align="center">
<b>Let Claude see the world through your eyes</b><br>
<sub>Built by <a href="https://github.com/mrdulasolutions">@mrdulasolutions</a></sub>
</p>

<p align="center">
<img src="https://img.shields.io/badge/Channel_Mode-Claude_Code_Direct-FF9500?style=flat-square&logo=anthropic&logoColor=white" />
<img src="https://img.shields.io/badge/iPhone-1080p_@_30fps-FF9500?style=flat-square&logo=apple&logoColor=white" />
<img src="https://img.shields.io/badge/Ray--Ban_Meta-720p_@_30fps-FF9500?style=flat-square&logo=meta&logoColor=white" />
<img src="https://img.shields.io/badge/TTS-ElevenLabs_Flash-FF9500?style=flat-square" />
</p>

---

**VisionClaude** turns your iPhone or Meta Ray-Ban Smart Glasses into Claude's eyes and ears. Your phone connects directly to your Claude Code session — speak naturally, and Claude sees what you see, responds with voice, and uses ALL your MCP tools and skills.

```
iPhone/Glasses  ──→  Channel Plugin  ──→  Claude Code (Opus)
  (camera+voice)     (WebSocket)          ALL your MCP tools
                                          ALL your skills
                                          Full Cowork session
```

## Quick Start (5 minutes)

### What You Need

| Requirement | How to Get It |
|---|---|
| macOS 13+ | You probably have this |
| Node.js 18+ | `brew install node` |
| Bun | `curl -fsSL https://bun.sh/install \| bash` |
| Xcode 26.4+ (the Meta glasses SDK needs it) | Mac App Store |
| iPhone (iOS 17.2+) | Physical device, USB cable |
| Claude Code CLI | `npm install -g @anthropic-ai/claude-code` |

### Step 1: Clone and Setup

```bash
git clone https://github.com/mrdulasolutions/visionclaude.git
cd visionclaude/ClaudeVision
./setup.sh
```

The interactive installer handles dependencies, API keys, and Xcode project generation:

<p align="center">
<img src="ClaudeVision/docs/images/setup-screenshot.png" alt="VisionClaude Setup" width="500" />
</p>

### Step 2: Start the Channel

Add VisionClaude as an MCP server in your project's `.mcp.json`:

```json
{
  "mcpServers": {
    "visionclaude": {
      "command": "bun",
      "args": ["run", "/path/to/visionclaude/ClaudeVision/channel/server.ts"]
    }
  }
}
```

Then launch Claude Code with the channel enabled:

```bash
claude --dangerously-load-development-channels "server:visionclaude"
```

### Step 3: Get Your Token

Open the dashboard in your browser:

```
http://localhost:18790
```

You'll see your **Channel Token**, your **Mac's IP address**, and copy buttons for both. The dashboard also lets you send messages to your phone, configure ElevenLabs TTS, and monitor activity.

### Step 4: Connect Your Phone

Open the VisionClaude app on your iPhone, go to **Settings**, and enter:

| Setting | Value |
|---|---|
| **Host** | Your Mac's IP (shown on dashboard) |
| **Port** | `18790` |
| **Channel Token** | Copy from dashboard |

Tap **Connect**. You should see a green status indicator — you're now talking directly to your Claude Code session.

### Step 5: Start Talking

Point your camera at something and say *"What am I looking at?"* — Claude describes it. Say *"Email this to my team"* — Claude uses your email MCP tool. Every tool and skill in your Cowork session is available through voice.

---

## Features

### Vision
- **iPhone camera** — 1920x1080 (1080p) @ 30fps, continuous autofocus
- **Meta Ray-Ban glasses** — 1280x720 (720p) @ 30fps via DAT SDK
- High-performance `CADisplayLink` renderer (smooth video, not snapshots)
- 85% JPEG quality for accurate text/brand/object identification

### Voice
- **STT**: Apple Speech Recognition (on-device, privacy-first)
- **TTS**: ElevenLabs Flash v2.5 with 10 selectable voices, or Apple TTS fallback
- Tap-to-interrupt: stop Claude mid-sentence
- Bluetooth mic routing for hands-free glasses operation
- Configurable from the web dashboard or iOS app settings

### Channel Dashboard (http://localhost:18790)

<p align="center">
<img src="ClaudeVision/docs/images/dashboard-screenshot.png" alt="VisionClaude Dashboard" width="500" />
</p>

- Retro terminal UI with live status monitoring
- Auto-detects and displays your Mac's IP
- One-click copy for token, IP, and all settings
- Send messages to your phone from your Mac
- Configure ElevenLabs API key directly
- Activity log showing all inbound/outbound messages
- Live client connection count

### Security / phone access

- **Localhost only by default.** The channel server binds to `127.0.0.1`, so nothing on your network can reach it until you say so.
- **Shared secret token.** It is auto-generated and required for every route and the websocket, except `/health` (which leaks nothing sensitive) and the static dashboard page. Comparison is constant-time.
- The token lives at `~/.claude/channels/visionclaude/.channel-token` (owner-only permissions). The server never prints it, only a masked version like `ab12...`. Copy it from that file, or from the dashboard on the same machine.
- The dashboard's `/token` endpoint only answers to connections that really come from loopback (checked by the real socket address, plus a Host header check to block DNS rebinding).
- Don't put the server behind `tailscale serve`, `tailscale funnel`, ngrok, or any other local proxy. Those forward traffic from 127.0.0.1, which makes outside requests look local. Bind to your Tailscale IP instead.
- Override the token with the `VISIONCLAUDE_TOKEN` env var if you want.

**Phone access, pick one:**

1. **Tailscale (recommended).** Install Tailscale on your Mac and phone, then bind to the Mac's Tailscale IP. Traffic stays inside your tailnet and only your devices can reach it.
   ```bash
   VISIONCLAUDE_BIND=100.x.y.z   # your Mac's Tailscale IP, from `tailscale ip -4`
   ```
2. **Trusted Wi-Fi.** Set `VISIONCLAUDE_BIND=0.0.0.0` (or your Mac's LAN IP) and use the token. This is plain http/ws, not encrypted, and the token is the only protection. Only do this on a network you trust, never on public Wi-Fi.

Set `VISIONCLAUDE_BIND` in the environment that launches the server, or add a line `VISIONCLAUDE_BIND=...` to `~/.claude/channels/visionclaude/.env`. The server logs a warning whenever it is bound to a non-loopback address.

**Do not set `ANTHROPIC_API_KEY` in your shell when using channel mode.** If it is set, Claude Code bills your API account. Leave it unset (`unset ANTHROPIC_API_KEY`) and Claude Code will use your Claude Max/Pro subscription login instead.

**Repo note:** `.claude/settings.local.json` is no longer committed and is git-ignored. Copy `.claude/settings.local.json.example` to `.claude/settings.local.json` and edit it for your own machine.

### Auto-Approve Permissions

By default, Claude Code prompts for approval on every action from the phone. Choose your comfort level:

**Replies only** (safest) — add to `.claude/settings.local.json`:
```json
{
  "permissions": {
    "allow": [
      "mcp__visionclaude__reply",
      "mcp__visionclaude__edit_message",
      "Read(~/.claude/channels/visionclaude/**)"
    ]
  }
}
```

**All VisionClaude tools** (convenient):
```bash
claude --dangerously-load-development-channels "server:visionclaude" \
  --allowedTools "mcp__visionclaude__*"
```

**Full hands-free** (use with care — skips ALL prompts):
```bash
claude --dangerously-load-development-channels "server:visionclaude" \
  -p bypassPermissions
```

---

## Gateway Mode (Alternative)

If you don't use Claude Code, the standalone gateway server works with just an Anthropic API key:

```bash
cd ClaudeVision/server
cp .env.example .env        # Add your ANTHROPIC_API_KEY
npm install && npm run build && npm start
```

Gateway Mode auto-discovers MCP servers from your Claude Desktop config and skills from your local repos. It uses the Claude API directly instead of going through Claude Code.

### Adding MCP Servers (Gateway Mode)

Edit `~/Library/Application Support/Claude/claude_desktop_config.json`:

**Local server:**
```json
{
  "mcpServers": {
    "slack": {
      "command": "npx",
      "args": ["-y", "@anthropic/mcp-slack"],
      "env": { "SLACK_BOT_TOKEN": "xoxb-your-token" }
    }
  }
}
```

**Remote server:**
```json
{
  "mcpServers": {
    "paysponge": {
      "url": "https://api.wallet.paysponge.com/mcp",
      "headers": { "Authorization": "Bearer your-api-key" }
    }
  }
}
```

Restart the gateway after changes: `lsof -ti:18790 | xargs kill -9 && npm start`

---

## Meta Ray-Ban Glasses

VisionClaude uses the Meta Wearables Device Access Toolkit (DAT SDK) **1.1.0**. It needs Xcode 26.4 or later and an iOS 17.2+ iPhone.

**1. Check your versions.** For SDK 1.1.0, Meta's [version dependencies](https://wearables.developer.meta.com/docs/develop/dat/version-dependencies/) page lists these minimums:

| What | Minimum |
|---|---|
| Meta AI app (iOS) | V292 |
| Ray-Ban Meta glasses | V130 |
| Ray-Ban Meta Optics glasses | V130 |
| Meta glasses | V130 |
| Meta Ray-Ban Display glasses | V130 |
| Oakley Meta HSTN / Vanguard glasses | V130 |

To check your glasses version: Meta AI app → Devices tab (the glasses icon) → pick your glasses → gear icon (Device settings) → General → About → Version. If it's below the minimum, update the glasses software. The Meta AI app version is under Settings → App Info.

**2. Pair your glasses** in the Meta AI app (Bluetooth), and make sure they show as connected.

**3. Verify your developer account (new).** Starting December 9, 2026, your developer account in the Wearables Developer Center must be verified through **business verification (BV)** or **identity verification (IDV)**, and you need a designated test account, before you can use Developer Mode in the Meta AI app. See [Developer account verification](https://wearables.developer.meta.com/docs/develop/verification/) for details. In practice:

- Open the Wearables Developer Center settings → **Members**, and click **Connect** in the **Meta account** column on your row. Your identity verification has to be approved before you can connect an account.
- Enter the email of the personal Meta account you use on your glasses, click **Get link**, then open the link and accept it while logged into that Meta account. It shows as **Pending** until you accept, then **Connected**.
- A business-verified team can also add shared test accounts under **Members** → **Team accounts**. Use an account made for testing, not someone's personal account.

**4. Turn on Developer Mode.** In the Meta AI app: Settings → App Info → tap the **App version** number five times until the Developer Mode toggle shows up, switch it on, and tap **Enable** to confirm. It stays on between sessions. Your app then shows up under Meta AI settings → App connections → Developer mode apps. Only one third-party app can stay registered in Developer Mode at a time, so registering VisionClaude unregisters any other one.

**5. Build and register.** Build the app in Xcode with your own signing team. In VisionClaude: Settings → **Connect Glasses via Meta AI** → approve in Meta AI. Then switch the camera source to **Meta Ray-Ban**. The first time you stream, Meta AI asks for camera permission (Allow once or Allow always).

**Heads up:**

- Your app hasn't been through Meta's review, so the confirmation screen on the glasses marks it as **unverified**. That's expected. (Meta documents this label in its Web Apps setup guide. The DAT docs don't spell it out, but VisionClaude is unreviewed too, so expect the same.)
- In 1.x, camera streaming runs over Wi-Fi. iOS will ask for Local Network access, and may ask to join a Wi-Fi network the glasses host. If you say no, the stream fails with a "glasses disconnected" error.
- `Info.plist` has a `MWDAT` section. `MetaAppID` and `ClientToken` now read from the `META_APP_ID` and `CLIENT_TOKEN` build settings, which are blank by default (the upstream repo had the original author's own values hardcoded, those are gone). Blank is what you want for Developer Mode: Meta's docs say Developer Mode skips the app check when `MetaAppID` is empty, `0`, or an unexpanded placeholder. When you register your own app in the Wearables Developer Center, set `META_APP_ID` and `CLIENT_TOKEN` in Xcode build settings (or an untracked .xcconfig), not in the plist.

### Display reply card (Meta Ray-Ban Display only)

If you have Meta Ray-Ban Display glasses, VisionClaude can also show a short text version of Claude's reply in the lens (about the first 200 characters), next to the normal audio. It uses the DAT Display module (`MWDATDisplay`) on the same session the camera already uses. It goes away by itself after about 20 seconds.

- Settings → **Lens Reply Card** → **Show replies in lens** is on by default. On Ray-Ban Meta and Oakley glasses (no display), or if the glasses decline the display, it quietly does nothing and audio works as before.
- **Neural Band dismiss (beta)** lets a Neural Band "select" clear the card early. It is **off by default**. It uses the DAT Inputs module (`MWDATInputs`), which is **beta**. Meta does not let you publish apps that use beta features, and Inputs only works on the development and beta release channels. Keep it off for any release build, and remove the `MWDATInputs` product and the Inputs code in `DisplayCardManager.swift` if you ship.
- The code lives in `ios/ClaudeVision/Services/DisplayCardManager.swift`.

The DAT SDK is included via SPM from [meta/meta-wearables-dat-ios](https://github.com/meta/meta-wearables-dat-ios) (`from: "1.1.0"`).

By using the Wearables Device Access Toolkit, you agree to the [Meta Wearables Developer Terms](https://wearables.developer.meta.com/terms) and [Acceptable Use Policy](https://wearables.developer.meta.com/acceptable-use-policy).

---

## ElevenLabs Voices

Configure via the web dashboard (http://localhost:18790) or iOS app Settings.

| Voice | Style | Gender |
|---|---|---|
| Rachel | Calm & warm | Female |
| Drew | Well-rounded | Male |
| Clyde | Deep & strong | Male |
| Paul | Ground news | Male |
| Domi | Assertive | Female |
| Dave | British conversational | Male |
| Fin | Irish | Male |
| Sarah | Soft & young | Female |
| Antoni | Well-rounded | Male |
| Elli | Young & emotional | Female |

Uses `eleven_flash_v2_5` model for lowest latency.

---

## Architecture

```
ClaudeVision/
├── channel/                    # Channel Mode (recommended)
│   ├── server.ts               # MCP channel + WebSocket + dashboard
│   ├── status.html             # Retro web dashboard
│   └── package.json
├── server/                     # Gateway Mode (standalone alternative)
│   ├── src/
│   │   ├── index.ts            # Express + branded ASCII console
│   │   ├── claude-client.ts    # Claude API + vision + tool loop
│   │   ├── mcp-manager.ts      # MCP server lifecycle (stdio + remote)
│   │   ├── skill-loader.ts     # SKILL.md auto-discovery
│   │   └── routes/             # REST endpoints
│   └── skills/                 # Built-in skills
├── ios/                        # iOS app (Swift/SwiftUI)
│   ├── Models/                 # Config, API types
│   ├── Services/               # Camera, speech, Ray-Ban, bridge
│   ├── ViewModels/             # Session orchestrator
│   └── Views/                  # UI (Apple HIG design)
├── setup.sh                    # Interactive installer
├── LICENSE                     # MIT
├── CONTRIBUTING.md
└── CODE_OF_CONDUCT.md
```

---

## License

MIT

## Disclaimer

This project is not affiliated with, endorsed by, or officially connected to Anthropic, PBC, Meta Platforms, Inc., or ElevenLabs, Inc. Claude is a trademark of Anthropic. Meta, Ray-Ban, and the Meta Wearables Device Access Toolkit are trademarks of Meta Platforms, Inc. ElevenLabs is a trademark of ElevenLabs, Inc.

---

<p align="center">
Built by <a href="https://github.com/mrdulasolutions">@mrdulasolutions</a>
</p>
