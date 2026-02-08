# CLAUDE.md — Technical context for AI agents

## Architecture

Fully self-contained Docker container running Claude Code + Chromium + the Claude Chrome extension. No host Chrome needed. Uses Xvfb for virtual display and noVNC for remote access.

### Data flow

```
Claude Code (container)
  → claude --claude-in-chrome-mcp (MCP server, spawned by Claude)
    → connects to Unix socket: /tmp/claude-mcp-browser-bridge-{USER}/{PID}.sock
      → NMH process (claude --chrome-native-host, spawned by Chromium)
        → Chrome Native Messaging (stdio)
          → Chrome Extension → chrome.debugger API → page control
```

### Protocol

Native Messaging framing on the Unix socket:
- **4 bytes** — message length (uint32, little-endian)
- **N bytes** — JSON payload (UTF-8)

Example command:
```json
{"method":"execute_tool","params":{"client_id":"claude-code","tool":"tabs_context_mcp","args":{"createIfEmpty":true}}}
```

## Key discoveries

### USER env var

Claude Code's MCP server resolves the socket directory from `$USER`. Docker does NOT set `$USER` from the Dockerfile `USER` directive. Without `ENV USER=claude`, the MCP server looks in `/tmp/claude-mcp-browser-bridge-unknown/`.

### chrome-native-host is NOT used by MCP

The file `~/.claude/chrome/chrome-native-host` is created for Chrome's `connectNative()` API. The MCP server does NOT spawn it — it directly watches the socket directory. The entrypoint creates this file because Claude Code expects it to exist.

### MV3 Service Worker 30-second idle timeout

Chrome kills idle MV3 service workers after 30 seconds. This timeout is **hardcoded in Blink** (`kServiceWorkerDefaultIdleDelayInSeconds = 30`). The flag `--disable-features=ExtensionServiceWorkerIdleTimeout` does **NOT exist**.

Only `chrome.runtime.sendMessage()` resets the idle timer. `chrome.runtime.connect()` ports do NOT prevent termination in modern Chrome.

### NMH idle timeout (~80 seconds)

The NMH process (`claude --chrome-native-host`) has an idle timeout of approximately 80 seconds when no MCP clients are actively communicating. Sending valid `execute_tool` messages through the Unix socket resets this timer.

### Extension must be installed from Chrome Web Store

Side-loading via `--load-extension` causes issues:
- Chrome shows "managed by organization" warnings
- Per-domain debugger permission prompts (unusable in headless mode)
- Extension integrity checks fail on patched files

Installing from CWS via the browser (accessible through noVNC) resolves all these issues. The extension data persists in a Docker volume.

### Chromium profile lock files

When using a persistent volume, stale `SingletonLock`/`SingletonSocket`/`SingletonCookie` files from previous container runs prevent Chromium from starting. The entrypoint removes them on each start.

### Socket permissions must be strict

The MCP server requires the socket directory to be `0700` and the socket file to be `0600`.

### --silent-debugger-extension-api

This Chromium flag suppresses the debugger infobar when the extension uses `chrome.debugger.attach()`. Required for headless operation.

## File overview

| File | Purpose |
|------|---------|
| `entrypoint.sh` | Xvfb, noVNC, NMH manifest, Chromium launch, lock cleanup |
| `Dockerfile` | debian:bookworm + Chromium + Xvfb + noVNC + Claude CLI |
| `docker-compose.yml` | Ports, volumes, env vars |
| `Makefile` | `up`, `shell`, `vnc`, `logs`, `reset` commands |

## Environment variables

| Variable | Where | Default | Purpose |
|----------|-------|---------|---------|
| `USER` | Dockerfile ENV | `claude` | Socket directory name |
| `CLAUDE_CREDENTIALS` | .env.local | — | OAuth JSON for ~/.claude/.credentials.json |
| `VNC_PASSWORD` | .env.local / compose | `claude` | noVNC connection password |
| `HOST_UID` | docker-compose arg | `501` | Container user UID (match host) |
| `HOST_GID` | docker-compose arg | `20` | Container user GID (match host) |

## Debugging

- Chromium logs: `~/chromium.log`
- MCP logs: `~/.cache/claude-cli-nodejs/-home-claude/mcp-logs-claude-in-chrome/*.jsonl`
- noVNC: http://localhost:6080/vnc.html (see live Chromium display)
- NMH socket: `ls /tmp/claude-mcp-browser-bridge-claude/*.sock`

### Manual test from inside the container

```bash
node -e "
const net = require('net');
const fs = require('fs');
const dir = '/tmp/claude-mcp-browser-bridge-claude';
const sock = fs.readdirSync(dir).filter(f => f.endsWith('.sock'))[0];
const s = net.createConnection(dir + '/' + sock, () => {
  const msg = Buffer.from(JSON.stringify({method:'execute_tool',params:{client_id:'test',tool:'tabs_context_mcp',args:{createIfEmpty:true}}}));
  const hdr = Buffer.alloc(4);
  hdr.writeUInt32LE(msg.length);
  s.write(Buffer.concat([hdr, msg]));
});
let buf = Buffer.alloc(0);
s.on('data', d => {
  buf = Buffer.concat([buf, d]);
  if (buf.length >= 4) {
    const len = buf.readUInt32LE(0);
    if (buf.length >= 4 + len) {
      console.log(JSON.parse(buf.slice(4, 4 + len).toString()));
      s.destroy();
    }
  }
});
s.on('error', e => console.log('error:', e.message));
"
```
