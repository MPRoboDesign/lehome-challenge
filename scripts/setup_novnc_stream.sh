#!/bin/bash
# Sets up browser-based Isaac Sim viewport streaming via noVNC on a RunPod pod.
# Run this once after SSH-ing into a fresh pod (with `sleep infinity` as the
# container start command override, so the entrypoint's headless kit doesn't
# control container survival).
#
# Usage: ./scripts/setup_novnc_stream.sh [novnc_port]
set -e

NOVNC_PORT="${1:-7860}"
MESA_EGL_VENDOR="/usr/share/glvnd/egl_vendor.d/50_mesa.json"
ASSET_ROOT="https://omniverse-content-production.s3-us-west-2.amazonaws.com/Assets/Isaac/5.1"

echo "==> Accepting Isaac Sim license/privacy terms (foreground, real pty required)"
/isaac-sim/license.sh && /isaac-sim/privacy.sh

echo "==> Installing noVNC stack (idempotent if already present)"
apt-get update -qq && apt-get install -y -qq xvfb x11vnc novnc websockify

if [ ! -f "$MESA_EGL_VENDOR" ]; then
    echo "FATAL: $MESA_EGL_VENDOR not found. Check 'ls /usr/share/glvnd/egl_vendor.d/'"
    echo "Isaac Sim's windowed mode will crash without a software EGL fallback"
    echo "if /dev/dri is missing from this container (run 'ls /dev/dri' to check)."
    exit 1
fi

echo "==> Cleaning up any previous instances"
pkill -9 Xvfb 2>/dev/null || true
pkill -9 x11vnc 2>/dev/null || true
pkill -9 websockify 2>/dev/null || true
pkill -9 -f "isaacsim.exp.full.kit" 2>/dev/null || true
sleep 1

echo "==> Starting virtual display on :1 (Mesa EGL override avoids the NVIDIA GBM crash)"
__EGL_VENDOR_LIBRARY_FILENAMES="$MESA_EGL_VENDOR" \
    Xvfb :1 -screen 0 1920x1080x24 -ac -noreset &
sleep 2
DISPLAY=:1 xdpyinfo > /dev/null 2>&1 || { echo "FATAL: Xvfb failed to start"; exit 1; }
echo "    Xvfb OK"

echo "==> Launching Isaac Sim (windowed, full kit, no streaming extensions needed)"
DISPLAY=:1 __EGL_VENDOR_LIBRARY_FILENAMES="$MESA_EGL_VENDOR" \
    /isaac-sim/kit/kit /isaac-sim/apps/isaacsim.exp.full.kit --allow-root \
    --/persistent/isaac/asset_root/default="$ASSET_ROOT" \
    --merge-config=/isaac-sim/config/open_endpoint.toml \
    > /tmp/isaacsim_vnc.log 2>&1 &
ISAAC_PID=$!
echo "    Isaac Sim PID: $ISAAC_PID"

echo "==> Waiting for Isaac Sim to finish loading (up to 3 minutes)"
for i in $(seq 1 90); do
    if grep -q "App is loaded" /tmp/isaacsim_vnc.log 2>/dev/null; then
        echo "    Isaac Sim Full App is loaded."
        break
    fi
    if ! kill -0 "$ISAAC_PID" 2>/dev/null; then
        echo "FATAL: Isaac Sim process died during startup. Check /tmp/isaacsim_vnc.log"
        tail -40 /tmp/isaacsim_vnc.log
        exit 1
    fi
    sleep 2
done

echo "==> Starting x11vnc on display :1"
x11vnc -display :1 -nopw -forever -shared -bg -o /tmp/x11vnc.log
sleep 1

echo "==> Starting websockify (noVNC) on 0.0.0.0:${NOVNC_PORT}"
nohup websockify --web /usr/share/novnc "0.0.0.0:${NOVNC_PORT}" localhost:5900 \
    > /tmp/novnc.log 2>&1 &
sleep 1

echo ""
echo "=================================================================="
echo "Done. Open this in a browser (use your pod's RunPod proxy domain):"
echo "  https://<pod-id>-${NOVNC_PORT}.proxy.runpod.net/vnc.html"
echo "=================================================================="
