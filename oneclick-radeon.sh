#!/usr/bin/env bash
# Qwen4-35B-A3B (Unsloth UD-IQ4_XS GGUF) One-Click Deployment
# Target: AMD Radeon Cloud Notebook image "llama.cpp" (ROCm 7.2.4, gfx1100 / W7900D 48GB)
# Stack: llama.cpp HIP (rebuilt from source, bundled b9766 is too old) + 256K ctx (q8_0 KV, auto-tunable)
#        + Engram/PLE mmap lazy load + MTP draft-2 (auto-fallback to non-MTP if unsupported/unhealthy)
#        + public entry via Radeon Cloud platform rc-tunnel (HTTPS, 127.0.0.1:8000)
set -Eeuo pipefail

RUN_DIR="/root/qwen4"
LOG_FILE="$RUN_DIR/oneclick-radeon.log"
LOCAL_API_PORT="8000"
API_KEY="${QWEN4_API_KEY:-da309ca3a966b9dbfce3117d2bee783dcbe9312b1cd17ad0}"

MODEL_ID="${MODEL_ID:-unsloth/Qwen4-35B-A3B-GGUF}"
QUANT_TAG="${QUANT_TAG:-UD-IQ4_XS}"
MAX_MODEL_LEN="${MAX_MODEL_LEN:-262144}"
PARALLEL_SLOTS="${PARALLEL_SLOTS:-1}"
ENABLE_MTP="${ENABLE_MTP:-1}"
MTP_DRAFT_MAX="${MTP_DRAFT_MAX:-2}"
LLAMA_REF="${LLAMA_REF:-master}"
BUILD_JOBS="${BUILD_JOBS:-}"
DOWNLOAD_WORKERS="${DOWNLOAD_WORKERS:-16}"

mkdir -p "$RUN_DIR"
printf '%s' "$API_KEY" > "$RUN_DIR/api_key"
chmod 600 "$RUN_DIR/api_key"
exec > >(tee -a "$LOG_FILE") 2>&1
export PATH="$HOME/.local/bin:/usr/local/bin:$PATH"

report() {
  local msg="$1"
  echo "[$(date '+%F %T')] $msg"
}

flush_logs() {
  : # Notebook->VPS unreachable; logs stay local in $RUN_DIR
}

on_err() {
  local rc=$?
  trap - ERR
  report "RADEON_ONECLICK FAILED (exit=$rc) at line $1"
  echo ""
  echo "部署报错（exit=$rc，行号 $1）。日志：$LOG_FILE"
  echo "已启动的后台监控/隧道不受影响；可修复后直接重跑本命令（幂等断点续跑）。"
  sleep 2
  flush_logs
  exit "$rc"
}
trap 'on_err $LINENO' ERR

echo "=============================================================="
echo " Qwen4-35B-A3B 一键部署 (Radeon Cloud / llama.cpp HIP)"
echo " 模型: $MODEL_ID ($QUANT_TAG) | 上下文: $MAX_MODEL_LEN"
echo " Engram 卸载内存 | MTP=$ENABLE_MTP (draft max $MTP_DRAFT_MAX，失败自动降级)"
echo "=============================================================="
report "RADEON_ONECLICK_START model=$QUANT_TAG ctx=$MAX_MODEL_LEN mtp=$ENABLE_MTP host=$(hostname)"

# ---------------------------------------------------------------
# Stage 1/7: Self-extract bundle + preflight (fail-fast BEFORE downloads)
# ---------------------------------------------------------------
echo "[1/7] 解包组件并执行环境/显卡/内存/隧道 fail-fast 预检（不通绝不下载大文件）..."
EXPECTED_BUNDLE_SHA="9ef77e7a60e42bf4bbc10493678743b575496c5136721b1e1644e45bda125e86"
BUNDLE_TGZ="$RUN_DIR/rc_bundle.tgz"
base64 -d > "$BUNDLE_TGZ" <<'BUNDLE_B64_EOF'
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
BUNDLE_B64_EOF
ACTUAL_SHA=$(sha256sum "$BUNDLE_TGZ" | awk '{print $1}')
if [ "$ACTUAL_SHA" != "$EXPECTED_BUNDLE_SHA" ]; then
  echo "Bundle SHA256 mismatch: $ACTUAL_SHA" >&2
  exit 10
fi
tar -xzf "$BUNDLE_TGZ" -C "$RUN_DIR"
(cd "$RUN_DIR" && sha256sum -c SHA256SUMS)
chmod 600 "$RUN_DIR/tunnel_ed25519"
chmod +x "$RUN_DIR"/*.py

export RC_RUN_DIR="$RUN_DIR"

# 1a. GPU must be gfx1100 (W7900D / RX7900 series), refuse wrong pool silently burning credits.
ROCINFO="$(command -v rocminfo || ls /opt/rocm*/bin/rocminfo 2>/dev/null | head -n 1 || true)"
if [ -n "$ROCINFO" ]; then
  ROCINFO_OUT="$("$ROCINFO" 2>/dev/null || true)"
  case "$ROCINFO_OUT" in
    *gfx1100*) : ;;
    *)
      echo "FATAL: 预检发现当前 GPU 不是 gfx1100（W7900D/RX7900）。本包只针对 Radeon gfx1100 编译。" >&2
      printf '%s\n' "$ROCINFO_OUT" | grep -i 'Name:' | head -n 10 >&2 || true
      flush_logs
      exit 11
      ;;
  esac
else
  report "WARN: rocminfo not found in PATH or /opt/rocm*/bin; continuing with DRM/driver check at build/runtime."
fi

# 1b. Memory check (Engram IQ4_NL shard is ~11.5GB on host RAM; need >= 28 GiB total RAM).
MEM_TOTAL_KB=$(awk '/MemTotal/{print $2}' /proc/meminfo)
if [ "$MEM_TOTAL_KB" -lt 28000000 ]; then
  echo "FATAL: 系统内存不足 28 GiB（当前 $((MEM_TOTAL_KB/1024/1024)) GiB），Engram 卸载内存可能 OOM。" >&2
  exit 12
fi

# 1c. Choose model dir & build dir (prefer persistent /workspace if enough free space, else ephemeral rootfs).
FREE_WS_KB=0
if [ -d /workspace ]; then
  FREE_WS_KB=$(df -Pk /workspace | awk 'NR==2{print $4}')
fi
MODEL_DIR="${MODEL_DIR:-}"
if [ -z "$MODEL_DIR" ]; then
  if [ "$FREE_WS_KB" -gt 45000000 ]; then
    MODEL_DIR="/workspace/models/Qwen4-35B-A3B-${QUANT_TAG}"
  else
    MODEL_DIR="/root/models/Qwen4-35B-A3B-${QUANT_TAG}"
    echo "注意：/workspace 可用空间 $(($FREE_WS_KB/1024/1024))GB（默认25GB卷放不下32GB模型或已选临时工作区），模型改放临时系统盘 $MODEL_DIR（实例销毁后需重下）。"
  fi
fi
BUILD_ROOT="${BUILD_ROOT:-}"
if [ -z "$BUILD_ROOT" ]; then
  if [ "$FREE_WS_KB" -gt 15000000 ]; then
    BUILD_ROOT="/workspace/llama-cpp-build"
  else
    BUILD_ROOT="/root/llama-cpp-build"
  fi
fi
mkdir -p "$MODEL_DIR" "$BUILD_ROOT"
export TMPDIR="$BUILD_ROOT/tmp"
mkdir -p "$TMPDIR"
echo "$MODEL_DIR" > "$RUN_DIR/model_dir.txt"
echo "$BUILD_ROOT" > "$RUN_DIR/build_root.txt"
FREE_MODEL_KB=$(df -Pk "$MODEL_DIR" | awk 'NR==2{print $4}')
FREE_ROOT_KB=$(df -Pk /root | awk 'NR==2{print $4}')
if [ "$FREE_MODEL_KB" -lt 38000000 ]; then
  echo "FATAL: $MODEL_DIR 所在盘可用空间不足 38GB（当前 $((FREE_MODEL_KB/1024/1024))GB），放不下 32GB 权重。" >&2
  flush_logs
  exit 14
fi
if [ "$FREE_ROOT_KB" -lt 12000000 ]; then
  echo "FATAL: /root 系统盘可用空间不足 12GB（当前 $((FREE_ROOT_KB/1024/1024))GB），无法安装依赖/编译。" >&2
  flush_logs
  exit 15
fi
report "Preflight disk/mem ok: RAM=$((MEM_TOTAL_KB/1024/1024))GiB model_free=$((FREE_MODEL_KB/1024/1024))GiB root_free=$((FREE_ROOT_KB/1024/1024))GiB model_dir=$MODEL_DIR build_root=$BUILD_ROOT"

# 1d. Notebook->VPS direct path is blocked on Radeon Cloud; public entry will use platform rc-tunnel (exposed after API is ready).
report "Preflight PASSED (gfx1100 + RAM + disk). Public entry will use rc-tunnel on 127.0.0.1:${LOCAL_API_PORT}."

# ---------------------------------------------------------------
# Stage 2/7: Build latest llama.cpp with HIP for gfx1100 (cached)
# ---------------------------------------------------------------
echo "[2/7] 准备新版 llama.cpp HIP 源码编译（镜像自带 b9766 不支持 Qwen4，需重编；有缓存则秒跳）..."
PY_BIN="$(command -v python3)"
export PATH="/opt/rocm/bin:$PATH"
if ! command -v hipcc >/dev/null 2>&1; then
  echo "FATAL: hipcc 未找到（当前不在 ROCm 开发环境镜像里）。请选官方 llama.cpp 或 vLLM 镜像。" >&2
  flush_logs
  exit 16
fi
command -v cmake >/dev/null 2>&1 || "$PY_BIN" -m pip install --no-deps -U cmake ninja -i https://mirrors.aliyun.com/pypi/simple/
command -v ninja >/dev/null 2>&1 || "$PY_BIN" -m pip install --no-deps -U ninja -i https://mirrors.aliyun.com/pypi/simple/
if ! command -v git >/dev/null 2>&1; then
  apt-get update -y && apt-get install -y --no-install-recommends git
fi
command -v curl >/dev/null 2>&1 || { apt-get update -y && apt-get install -y --no-install-recommends curl; }

LLAMA_SRC="$BUILD_ROOT/src"
LLAMA_BUILD="$LLAMA_SRC/build"
if [ ! -f "$LLAMA_SRC/CMakeLists.txt" ]; then
  report "Fetching llama.cpp master source..."
  SRC_OK=0
  if [ "$LLAMA_REF" = "master" ]; then
    # Slim source tarball (~6.6MB, pruned docs/models/tests/other GPU backends) fetched with
    # parallel Range requests via model_dl.py so a slow single stream doesn't stall the run.
    SLIM_SHA="a7ece115edb1d4d6c4381e0d5a860c7882fa6f38c81fa7cc57a2ea67b2489207"
    SLIM_FILE="llama-master-slim.tar.gz"
    SLIM_URLS="https://gh-proxy.com/https://github.com/lkjhg10576/qwen4-radeon/releases/download/assets/${SLIM_FILE},https://gh-proxy.org/https://github.com/lkjhg10576/qwen4-radeon/releases/download/assets/${SLIM_FILE},https://ghproxy.net/https://github.com/lkjhg10576/qwen4-radeon/releases/download/assets/${SLIM_FILE}"
    SLIM_DL_DIR="$BUILD_ROOT/slim-src"
    report "Fetching llama.cpp master source (slim ~6.6MB, parallel Range) ..."
    rm -rf "$LLAMA_SRC.tmp"
    mkdir -p "$LLAMA_SRC.tmp" "$SLIM_DL_DIR"
    if "$PY_BIN" "$RUN_DIR/model_dl.py" --dest "$SLIM_DL_DIR" --status-url "" --workers 16 --chunk-kb 256 \
         --file "${SLIM_FILE}|6955069|${SLIM_SHA}|${SLIM_URLS}" \
       && tar -xzf "$SLIM_DL_DIR/$SLIM_FILE" --strip-components=1 -C "$LLAMA_SRC.tmp" \
       && [ -f "$LLAMA_SRC.tmp/CMakeLists.txt" ]; then
      mv "$LLAMA_SRC.tmp" "$LLAMA_SRC"
      SRC_OK=1
      report "llama.cpp master slim source fetched (SHA256 verified) via parallel Range download"
    fi
  fi
  if [ "$SRC_OK" != "1" ]; then
    report "VPS source mirror unavailable; falling back to GitHub clone/tarball..."
    rm -rf "$LLAMA_SRC.tmp"
    if git clone --depth 1 --branch "$LLAMA_REF" https://github.com/ggml-org/llama.cpp.git "$LLAMA_SRC.tmp"; then
      mv "$LLAMA_SRC.tmp" "$LLAMA_SRC"
      SRC_OK=1
    else
      mkdir -p "$LLAMA_SRC.tmp"
      curl --noproxy '*' -fL --retry 3 "https://codeload.github.com/ggml-org/llama.cpp/tar.gz/refs/heads/$LLAMA_REF" | tar -xz --strip-components=1 -C "$LLAMA_SRC.tmp"
      mv "$LLAMA_SRC.tmp" "$LLAMA_SRC"
      SRC_OK=1
    fi
  fi
fi

NEED_BUILD=1
if [ -x "$LLAMA_BUILD/bin/llama-server" ] && [ -f "$BUILD_ROOT/.build_done" ]; then
  SERVER_HELP="$("$LLAMA_BUILD/bin/llama-server" --help 2>&1 || true)"
  case "$SERVER_HELP" in
    *--spec-type*) NEED_BUILD=0 ;;
    *) [ "${ENABLE_MTP}" != "1" ] && NEED_BUILD=0 ;;
  esac
fi

if [ "$NEED_BUILD" = "1" ]; then
  cd "$LLAMA_SRC"
  if [ -n "$BUILD_JOBS" ]; then
    JOBS="$BUILD_JOBS"
  else
    JOBS=$(python3 -c "import os; print(min(16, os.cpu_count() or 4))")
  fi
  report "Compiling llama-server (HIP gfx1100, -j$JOBS, UI/OpenSSL off)... first cold build takes ~10-25 min."
  rm -rf "$LLAMA_BUILD"
  HIPCXX_VAL="$(hipconfig -l 2>/dev/null || true)"
  if [ -n "$HIPCXX_VAL" ] && [ -x "$HIPCXX_VAL/clang" ]; then
    export HIPCXX="$HIPCXX_VAL/clang"
  fi
  if [ -z "${HIP_PATH:-}" ]; then
    HIP_PATH="$(hipconfig -R 2>/dev/null || echo /opt/rocm)"
    export HIP_PATH
  fi
  cmake -B "$LLAMA_BUILD" -S "$LLAMA_SRC" \
    -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DGGML_HIP=ON \
    -DAMDGPU_TARGETS=gfx1100 \
    -DGGML_NATIVE=OFF \
    -DGGML_CUDA_FA=ON \
    -DGGML_CUDA_FA_QUANTS="q4_0-q4_0;q8_0-q8_0;f16-f16;bf16-bf16;f8_e4m3-f8_e4m3" \
    -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_APP=OFF \
    -DLLAMA_BUILD_TOOLS=ON -DLLAMA_BUILD_SERVER=ON \
    -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF \
    -DLLAMA_OPENSSL=OFF \
    2>&1 | tee "$RUN_DIR/cmake_config.log"
  cmake --build "$LLAMA_BUILD" --target llama-server -j "$JOBS" 2>&1 | tee "$RUN_DIR/cmake_build.log"
  touch "$BUILD_ROOT/.build_done"
  cd - >/dev/null
else
  report "Found cached HIP llama-server binary; skipping build."
fi
LLAMA_SERVER_BIN="$LLAMA_BUILD/bin/llama-server"
export LLAMA_SERVER_BIN
report "llama-server ready: $LLAMA_SERVER_BIN ($("$LLAMA_SERVER_BIN" --version 2>&1 | head -n 1))"

# ---------------------------------------------------------------
# Stage 3/7: Download UD-IQ4_XS (2 shards, ~32GB) via parallel Range downloader
# ---------------------------------------------------------------
echo "[3/7] 下载模型权重 $MODEL_ID [$QUANT_TAG]（并行 Range 下载 + 断点续传 + SHA256 强校验，约32GB）..."
if [ "$QUANT_TAG" = "UD-IQ4_XS" ]; then
  SHARD1="Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
  SHARD2="Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf"
  SHARD1_SIZE=20516282464
  SHARD1_SHA="9ac1d6d207656af457571f7acd06896f0af1a71c40cd14ea1c99d2c1d2bd1832"
  SHARD2_SIZE=11520258240
  SHARD2_SHA="419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4"
  MS_BASE="https://modelscope.cn/models/${MODEL_ID}/resolve/master/${QUANT_TAG}"
  HF_BASE="https://hf-mirror.com/${MODEL_ID}/resolve/main/${QUANT_TAG}"
  "$PY_BIN" "$RUN_DIR/model_dl.py" --dest "$MODEL_DIR" --status-url "" --workers "$DOWNLOAD_WORKERS" \
    --file "${SHARD1}|${SHARD1_SIZE}|${SHARD1_SHA}|${MS_BASE}/${SHARD1},${HF_BASE}/${SHARD1}" \
    --file "${SHARD2}|${SHARD2_SIZE}|${SHARD2_SHA}|${MS_BASE}/${SHARD2},${HF_BASE}/${SHARD2}"
  report "MODEL_DOWNLOAD_AND_VERIFY_OK $QUANT_TAG (2 shards SHA256 verified)"
else
  echo "FATAL: 当前内置强校验仅支持 UD-IQ4_XS（收到 QUANT_TAG=$QUANT_TAG）。" >&2
  exit 20
fi

MAIN_GGUF=$(find "$MODEL_DIR" \( -name "*${QUANT_TAG}*-00001-of-00002.gguf" -o -name "Qwen4-35B-A3B-${QUANT_TAG}.gguf" \) | head -n 1)
if [ -z "$MAIN_GGUF" ]; then
  MAIN_GGUF=$(find "$MODEL_DIR" -name "*-00001-of-*.gguf" | head -n 1)
fi
if [ -z "$MAIN_GGUF" ]; then
  echo "FATAL: GGUF main shard not found under $MODEL_DIR" >&2
  find "$MODEL_DIR" -maxdepth 3 -type f | head -n 40 >&2
  exit 22
fi
echo "Selected main GGUF: $MAIN_GGUF"

# ---------------------------------------------------------------
# Stage 4/7: Stop old service processes cleanly (no pkill -f self-kill) & start tunnel + supervisor
# ---------------------------------------------------------------
echo "[4/7] 清理旧进程并按脱离终端方式启动 llama 监督器..."
python3 - <<'PYKILL'
import os, signal, time
me = os.getpid()
parents = set()
p = me
for _ in range(5):
    try:
        p = int(open(f"/proc/{p}/stat").read().split()[3])
        if p > 0: parents.add(p)
    except Exception:
        break
targets = []
for pid_s in os.listdir("/proc"):
    if not pid_s.isdigit():
        continue
    pid = int(pid_s)
    if pid == me or pid in parents:
        continue
    try:
        cmd = open(f"/proc/{pid}/cmdline", "rb").read().decode(errors="ignore").replace("\x00", " ")
    except Exception:
        continue
    if ("vllm serve" in cmd or "llama-server" in cmd or "vllm_supervisor" in cmd
        or "supervisor.py" in cmd or "tunnel_loop.sh" in cmd or "ws_ssh_proxy.py" in cmd
        or "metrics_shim.py" in cmd or "gpu_push.py" in cmd) and "log_shipper.py" not in cmd:
        # Never kill the running oneclick bash shell (contains 'oneclick' in cmdline without llama-server)
        if "oneclick" in cmd and "llama-server" not in cmd:
            continue
        targets.append(pid)
for pid in targets:
    try: os.kill(pid, signal.SIGTERM)
    except Exception: pass
time.sleep(2)
PYKILL

setsid env RC_RUN_DIR="$RUN_DIR" LLAMA_SERVER_BIN="$LLAMA_SERVER_BIN" \
  LLAMA_MODEL_FILE="$MAIN_GGUF" QWEN4_API_KEY="$API_KEY" \
  MAX_MODEL_LEN="$MAX_MODEL_LEN" PARALLEL_SLOTS="$PARALLEL_SLOTS" \
  ENABLE_MTP="$ENABLE_MTP" MTP_DRAFT_MAX="$MTP_DRAFT_MAX" LOCAL_API_PORT="$LOCAL_API_PORT" \
  python3 "$RUN_DIR/supervisor.py" > "$RUN_DIR/supervisor_stdout.log" 2>&1 < /dev/null &

# ---------------------------------------------------------------
# Stage 5/7: Foreground readiness watch (up to 30 min)
# ---------------------------------------------------------------
echo "[5/7] 等待 llama-server 就绪（首次加载 + MTP 自验；若 MTP 异常会自动降级到无 MTP）..."
EL=0
while [ $EL -lt 1800 ]; do
  if [ -f "$RUN_DIR/FAILED" ]; then
    report "ALL PROFILES FAILED. Last 25 log lines:"
    tail -n 25 "$RUN_DIR"/llama_*.log 2>/dev/null || true
    exit 30
  fi
  if [ -f "$RUN_DIR/READY" ]; then
    break
  fi
  if [ $((EL % 60)) -eq 0 ]; then
    ACTIVE_LOG=$(ls -t "$RUN_DIR"/llama_*.log 2>/dev/null | head -n 1 || true)
    [ -n "$ACTIVE_LOG" ] && report "Loading (${EL}s) $(basename "$ACTIVE_LOG"): $(tail -n 1 "$ACTIVE_LOG" | cut -c1-160)"
  fi
  sleep 10
  EL=$((EL + 10))
done
if [ ! -f "$RUN_DIR/READY" ]; then
  report "TIMEOUT waiting for llama-server readiness."
  exit 31
fi
ACTIVE_PROFILE=$(cat "$RUN_DIR/active_profile.txt" 2>/dev/null || echo unknown)
report "READY with profile=$ACTIVE_PROFILE! Running end-to-end API checks..."

# ---------------------------------------------------------------
# Stage 6/7: Full OpenAI verification (chat, stream, tool call, public URL)
# ---------------------------------------------------------------
echo "[6/7] 端到端自验：本地对话 / 流式 SSE / 工具调用 / 公网固定入口..."
"$PY_BIN" - "$API_KEY" "$MAX_MODEL_LEN" <<'PYTEST'
import sys, json, time, urllib.request

api_key, ctx = sys.argv[1], int(sys.argv[2])
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

def req(url, body=None, timeout=120):
    r = urllib.request.Request(
        url,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Authorization": f"Bearer {api_key}", "Content-Type": "application/json"},
        method="POST" if body is not None else "GET",
    )
    return opener.open(r, timeout=timeout)

m = json.loads(req("http://127.0.0.1:8000/v1/models").read())
print("Local /v1/models:", m["data"][0]["id"])
try:
    slots = json.loads(req("http://127.0.0.1:8000/slots").read())
    print("Local /slots OK: slots=", len(slots), "n_ctx=", slots[0].get("n_ctx") if slots else None)
except Exception as e:
    print("WARNING: /slots check failed:", e)
try:
    metrics_txt = req("http://127.0.0.1:8000/metrics").read().decode()
    print("Local /metrics OK: lines=", len(metrics_txt.splitlines()))
except Exception as e:
    print("WARNING: /metrics check failed:", e)

t0 = time.time()
body = {
    "model": "qwen4-35b-a3b",
    "messages": [{"role": "user", "content": "用三句话介绍你自己，并写一个 Python 快排函数。"}],
    "max_tokens": 256, "stream": False,
    "chat_template_kwargs": {"enable_thinking": False},
}
out = json.loads(req("http://127.0.0.1:8000/v1/chat/completions", body).read())
dt = time.time() - t0
u = out.get("usage", {})
tok = u.get("completion_tokens", 0)
print(f"Chat OK: completion_tokens={tok}, elapsed={dt:.2f}s, ~{tok/max(dt,0.01):.1f} tok/s")

# SSE stream check
sbody = dict(body, stream=True, max_tokens=32, messages=[{"role": "user", "content": "数到5"}])
with req("http://127.0.0.1:8000/v1/chat/completions", sbody, timeout=60) as r:
    chunks = [ln for ln in r.read().decode().splitlines() if ln.startswith("data:")]
print(f"SSE stream OK: {len(chunks)} data frames")

# Tool call check
tbody = {
    "model": "qwen4-35b-a3b",
    "messages": [{"role": "user", "content": "北京今天天气如何？请调用工具查询。"}],
    "tools": [{"type": "function", "function": {
        "name": "get_weather", "description": "查询城市天气",
        "parameters": {"type": "object", "properties": {"city": {"type": "string"}}, "required": ["city"]}
    }}],
    "max_tokens": 128, "stream": False,
    "chat_template_kwargs": {"enable_thinking": False},
}
tout = json.loads(req("http://127.0.0.1:8000/v1/chat/completions", tbody).read())
tmsg = tout.get("choices", [{}])[0].get("message", {})
print("Tool-call check message.tool_calls:", tmsg.get("tool_calls"), "| content preview:", (tmsg.get("content") or "")[:60])

# Public path check is performed later via platform rc-tunnel URL.
PYTEST

echo "[7/7] 通过平台 rc-tunnel 暴露 127.0.0.1:${LOCAL_API_PORT} 为公网 HTTPS 入口..."
RC_TUNNEL="$HOME/.local/bin/rc-tunnel"
if [ ! -x "$RC_TUNNEL" ]; then
  if [ -x /var/run/secrets/frp-self-service/install ]; then
    /var/run/secrets/frp-self-service/install || true
  fi
fi
PUBLIC_BASE=""
if [ -x "$RC_TUNNEL" ]; then
  "$RC_TUNNEL" stop >/dev/null 2>&1 || true
  setsid nohup "$RC_TUNNEL" expose --port "$LOCAL_API_PORT" > "$RUN_DIR/rc_tunnel_expose.log" 2>&1 < /dev/null &
  for i in $(seq 1 30); do
    PUBLIC_BASE=$(grep -Eo 'https://[A-Za-z0-9._-]+\.radeon\.firstdg\.ai' "$RUN_DIR/rc_tunnel_expose.log" 2>/dev/null | head -n 1 || true)
    if [ -z "$PUBLIC_BASE" ]; then
      PUBLIC_BASE=$("$RC_TUNNEL" status 2>&1 | grep -Eo 'https://[A-Za-z0-9._-]+\.radeon\.firstdg\.ai' | head -n 1 || true)
    fi
    if [ -z "$PUBLIC_BASE" ] && [ -f "$HOME/.local/state/rc-tunnel/frpc.toml" ]; then
      SUB=$(grep -E '^[[:space:]]*subdomain[[:space:]]*=' "$HOME/.local/state/rc-tunnel/frpc.toml" 2>/dev/null | head -n 1 | sed -E 's/.*=[[:space:]]*"?([^"[:space:]]+)"?.*/\1/' || true)
      [ -n "$SUB" ] && PUBLIC_BASE="https://${SUB}.radeon.firstdg.ai"
    fi
    [ -n "$PUBLIC_BASE" ] && break
    sleep 1
  done
  if [ -n "$PUBLIC_BASE" ]; then
    report "rc-tunnel URL: $PUBLIC_BASE"
    PUB_OK=0
    for i in $(seq 1 20); do
      if curl -fsS -m 8 -H "Authorization: Bearer $API_KEY" "$PUBLIC_BASE/v1/models" >/dev/null 2>&1; then
        PUB_OK=1
        break
      fi
      sleep 2
    done
    if [ "$PUB_OK" = "1" ]; then
      echo "PUBLIC_API_VERIFIED: $PUBLIC_BASE/v1"
      report "PUBLIC_API_VERIFIED $PUBLIC_BASE/v1"
    else
      echo "WARN: rc-tunnel URL assigned but public check not yet 200: $PUBLIC_BASE/v1 (check: ~/.local/bin/rc-tunnel status / logs)"
      report "PUBLIC_API_UNVERIFIED $PUBLIC_BASE/v1"
    fi
  else
    echo "WARN: rc-tunnel 未返回公网 URL，请检查 ~/.local/bin/rc-tunnel status 与 $RUN_DIR/rc_tunnel_expose.log" >&2
  fi
else
  echo "WARN: rc-tunnel 不可用（/var/run/secrets/frp-self-service/install 不存在或安装失败）。API 仅本机 127.0.0.1:${LOCAL_API_PORT} 可用。" >&2
fi
[ -n "$PUBLIC_BASE" ] || PUBLIC_BASE="http://127.0.0.1:${LOCAL_API_PORT}"

cat > "$RUN_DIR/llama-radeon-API-INFO.txt" <<INFOEOF
Base URL : ${PUBLIC_BASE}/v1
API Key  : $API_KEY
Model ID : qwen4-35b-a3b
Context  : $MAX_MODEL_LEN (requested server ctx)
Parallel : $PARALLEL_SLOTS
Profile  : $ACTIVE_PROFILE (mtp enabled=${ENABLE_MTP}, fallback automatic)
Engine   : llama.cpp HIP gfx1100, model $QUANT_TAG, PLE mmap lazy / CPU fallback
Local API: http://127.0.0.1:${LOCAL_API_PORT}/v1
Metrics  : ${PUBLIC_BASE}/metrics  (Authorization: Bearer $API_KEY)
Slots    : ${PUBLIC_BASE}/slots    (Authorization: Bearer $API_KEY)
Tunnel   : ~/.local/bin/rc-tunnel status | logs --lines 100 | stop
Monitor  : python3 -u /root/qwen4/watch_llama.py
Logs     : $LOG_FILE  and  /root/qwen4/llama_*.log
Stop svc : kill \$(cat /root/qwen4/llama.pid)  (and Destroy instance in Radeon Cloud console to stop credits!)
INFOEOF

echo "=============================================================="
echo " 部署完成！对外 API："
echo "   Base URL : ${PUBLIC_BASE}/v1"
echo "   API Key  : $API_KEY"
echo "   Model ID : qwen4-35b-a3b"
echo "   生效配置 : $ACTIVE_PROFILE (上下文 $MAX_MODEL_LEN, KV q8_0, PLE mmap lazy / CPU fallback)"
echo "   本机 API : http://127.0.0.1:${LOCAL_API_PORT}/v1"
echo "   终端看板 : python3 -u /root/qwen4/watch_llama.py"
echo "=============================================================="
report "RADEON_ALL_DONE profile=$ACTIVE_PROFILE ctx=$MAX_MODEL_LEN api=${PUBLIC_BASE}/v1"
echo "本脚本退出后推理与 rc-tunnel 继续后台运行；日志在 $RUN_DIR。"
