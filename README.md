# Chrome Headless for Claude Code in Docker

Run Claude Code inside a Docker container with a full Chromium browser — no host Chrome needed.

## What it does

Claude Code has a "Claude in Chrome" feature that lets it control a browser — navigate pages, fill forms, take screenshots, etc. This project runs everything (Claude Code + Chromium + the Chrome extension) inside a single Docker container using Xvfb as a virtual display.

## How it works

```
Container
Claude Code
    |
    v
MCP server (claude --claude-in-chrome-mcp)
    |
    v
NMH Unix socket (/tmp/claude-mcp-browser-bridge-claude/*.sock)
    |
    v
NMH process (claude --chrome-native-host) ← spawned by Chromium
    |
    v
Chrome Extension (via Native Messaging) → chrome.debugger API → pages
```

The browser display is accessible via noVNC (web-based) for initial setup and debugging.

## Prerequisites

- Docker (Docker Desktop, OrbStack, or similar)
- Claude account credentials

## Setup

1. **Create `.env.local`** with your credentials:

   ```
   CLAUDE_CREDENTIALS={"claudeAiOauth":{"accessToken":"...","refreshToken":"...","expiresAt":...}}
   ```

   You can find these in `~/.claude/.credentials.json` on your host.

   Optionally, set a custom VNC password (default is `claude`):

   ```
   VNC_PASSWORD=mysecretpassword
   ```

2. **Build and start** the container:

   ```bash
   make up
   ```

3. **First run only — install the Chrome extension:**

   Open http://localhost:6080/vnc.html to see the Chromium display. Enter the VNC password when prompted (default: `claude`). The browser opens `claude.ai/chrome` automatically. Install the Claude extension from Chrome Web Store and sign in to your Anthropic account.

   This is persisted in a Docker volume — you only need to do this once.

4. **Inside the container**, start Claude:

   ```bash
   claude --chrome
   ```

5. Ask Claude to do something in Chrome, e.g. `open google.com and take a screenshot`.

## Commands

| Command      | Description                                      |
|-------------|--------------------------------------------------|
| `make up`   | Build image and start interactive shell           |
| `make shell`| Open additional terminal in the container          |
| `make vnc`  | Open noVNC in browser (see Chromium display)       |
| `make logs` | Show Chromium logs                                 |
| `make reset`| Delete persisted Chromium data (re-do extension setup) |

## Related

- [`vaclavpavek/claude-code-remote-chrom`](https://github.com/vaclavpavek/claude-code-remote-chrome) — Alternative setup where Chrome runs on the host and is bridged into the container via TCP.
- [anthropics/claude-code#15450](https://github.com/anthropics/claude-code/issues/15450) — Feature request for remote development support.
