#!/usr/bin/env bash
# Start/stop/check ComfyUI (video: MiniMax H3, Wan 2.1) on the DGX Spark from this machine.
#   spark-comfyui.sh start | stop | status | logs
# vLLM holds ~100 GB of the Spark's 121 GB, so `start` stops it and records the model;
# `stop` starts that model again. ComfyUI has no login: it binds the Spark's tailnet IP only.
# SPARK_HOST (user@host) is required so no address lands in the repo.
# Spark side: ~/ComfyUI (venv .venv), installed by ~/comfyui-install.sh, models by ~/comfyui-models.sh.
set -euo pipefail
HOST=${SPARK_HOST:?set SPARK_HOST, e.g. user@100.x.y.z}
PORT=${PORT:-8188}
CMD=${1:-status}
ADDR=${HOST#*@}
URL="http://$ADDR:$PORT"
MARK='~/.comfyui-stopped-vllm'

remote() { ssh -o ConnectTimeout=15 "$HOST" "$@"; }
running() { remote "pgrep -f '[C]omfyUI/main.py' >/dev/null"; }

case $CMD in
  start)
    if running; then echo "ComfyUI already running: $URL"; exit 0; fi
    remote "m=\$(pgrep -af '[v]llm serve' | grep -o 'served-model-name [^ ]*' | cut -d' ' -f2)
      if [ -n \"\$m\" ]; then echo \"\$m\" > $MARK; echo \"Stopping vLLM (\$m) to free memory...\"
        pkill -f '[v]llm serve'; while pgrep -f '[v]llm serve' >/dev/null; do sleep 2; done; fi
      # Triton JIT-compiles a C helper; the system Python has no dev headers (no sudo), so use uv's 3.12 ones.
      export C_INCLUDE_PATH=\$(ls -d ~/.local/share/uv/python/cpython-3.12.*/include/python3.12 | tail -1)
      cd ~/ComfyUI && nohup .venv/bin/python \$HOME/ComfyUI/main.py --listen \$(tailscale ip -4) --port $PORT \
        >> ~/comfyui.log 2>&1 < /dev/null &"
    echo "Waiting for ComfyUI..."
    for _ in $(seq 1 60); do  # 5 min
      curl -sf -m 5 "$URL/system_stats" >/dev/null && { echo "Ready: $URL"; exit 0; }
      running || { echo "ComfyUI exited; tail of log:"; remote "tail -20 ~/comfyui.log"; exit 1; }
      sleep 5
    done
    echo "Not ready after 5 min; check: $0 logs"; exit 1 ;;
  stop)
    remote "pkill -f '[C]omfyUI/main.py' && while pgrep -f '[C]omfyUI/main.py' >/dev/null; do sleep 2; done; echo 'ComfyUI stopped'" \
      || echo "ComfyUI not running"
    m=$(remote "cat $MARK 2>/dev/null; rm -f $MARK")
    if [ -n "$m" ]; then
      echo "Restarting vLLM ($m)..."
      SPARK_HOST=$HOST "$(dirname "$0")/spark-vllm.sh" start "$m"
    fi ;;
  status)
    if running; then echo "ComfyUI running: $URL"; else echo "ComfyUI not running"; fi
    remote "[ -f $MARK ] && echo \"vLLM stopped for ComfyUI (was \$(cat $MARK))\"" || true ;;
  logs)
    remote "tail -f ~/comfyui.log" ;;
  *) echo "usage: $0 start | stop | status | logs"; exit 1 ;;
esac
