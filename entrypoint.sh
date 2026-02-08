#!/bin/bash
set -e

# --- Credentials ---
if [ -n "$CLAUDE_CREDENTIALS" ]; then
    mkdir -p ~/.claude
    echo "$CLAUDE_CREDENTIALS" > ~/.claude/.credentials.json
fi

# chrome-native-host must exist (Claude Code checks for it)
mkdir -p ~/.claude/chrome
cat > ~/.claude/chrome/chrome-native-host << 'SCRIPT'
#!/bin/bash
exec "$HOME/.local/bin/claude" --chrome-native-host
SCRIPT
chmod +x ~/.claude/chrome/chrome-native-host

# --- Xvfb (virtual display) ---
export DISPLAY=:99
Xvfb :99 -screen 0 1920x1080x24 -ac >/dev/null 2>&1 &
sleep 1

if ! pgrep -x Xvfb >/dev/null; then
    echo "ERROR: Xvfb failed to start"
    exit 1
fi
echo "Xvfb started on :99"

# --- noVNC (browser-based VNC at http://localhost:6080/vnc.html) ---
VNC_PASSWORD="${VNC_PASSWORD:-claude}"
x11vnc -display :99 -forever -shared -rfbport 5900 -passwd "$VNC_PASSWORD" -localhost >/dev/null 2>&1 &
websockify --web /usr/share/novnc/ 6080 localhost:5900 >/dev/null 2>&1 &
echo "noVNC: http://localhost:6080/vnc.html (password: $VNC_PASSWORD)"

# --- NMH manifest (must be created on every start - volume mount may be empty) ---
mkdir -p ~/.config/chromium/NativeMessagingHosts
echo '{"name":"com.anthropic.claude_code_browser_extension","description":"Claude Code NMH","path":"'"$HOME"'/chrome-native-host.sh","type":"stdio","allowed_origins":["chrome-extension://fcoeoabgfenejglbffodgkkbkcdhcgfn/"]}' \
    > ~/.config/chromium/NativeMessagingHosts/com.anthropic.claude_code_browser_extension.json

# --- Chromium ---
# Remove stale lock files from previous container runs (volume persistence)
rm -f ~/.config/chromium/SingletonLock ~/.config/chromium/SingletonSocket ~/.config/chromium/SingletonCookie

setsid chromium \
    --no-first-run \
    --no-default-browser-check \
    --disable-gpu \
    --no-sandbox \
    --disable-dev-shm-usage \
    --disable-background-timer-throttling \
    --disable-backgrounding-occluded-windows \
    --disable-renderer-backgrounding \
    --silent-debugger-extension-api \
    --disable-session-crashed-bubble \
    --disable-component-update \
    --disable-default-apps \
    --disable-hang-monitor \
    --window-size=1920,1080 \
    --start-maximized \
    --user-data-dir="/home/${USER}/.config/chromium" \
    https://claude.ai/chrome \
    2>~/chromium.log &

sleep 2
if pgrep -x chromium >/dev/null; then
    echo "Chromium started"
else
    echo "ERROR: Chromium failed to start:"
    cat ~/chromium.log
fi

exec "$@"