#!/usr/bin/env bash
# Qwen4-35B-A3B (Unsloth UD-IQ4_XS GGUF) One-Click Deployment
# Target: AMD Radeon Cloud Notebook image "llama.cpp" (ROCm 7.2.4, gfx1100 / W7900D 48GB)
# Stack: llama.cpp HIP (rebuilt from source, bundled b9766 is too old) + 256K ctx (q8_0 KV, auto-tunable)
#        + Engram/PLE mmap lazy load + MTP draft-2 (auto-fallback to non-MTP if unsupported/unhealthy)
#        + public entry via Radeon Cloud platform rc-tunnel (HTTPS, 127.0.0.1:8000)
set -Eeuo pipefail

RUN_DIR="/root/qwen4"
LOG_FILE="$RUN_DIR/oneclick-radeon.log"
STAGE_HOST="183.66.27.20"
PUBLIC_API_PORT="31601"
LOCAL_API_PORT="8000"
TUNNEL_REMOTE_PORT="18001"
STATUS_TOKEN="62a2abc908c21956d583d66b64a25e0c"
GPU_DASH_URL="http://183.66.27.20:31601/gpu/7c3fbba7b053aefcff6d8c9d"
STATUS_URL="http://${STAGE_HOST}:${PUBLIC_API_PORT}/__qwen4_status/${STATUS_TOKEN}"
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
EXPECTED_BUNDLE_SHA="a9ee88be55e794efc8e97bc0615b52f04319f8bcc5df85e7c4e0613da8c7b90a"
BUNDLE_TGZ="$RUN_DIR/rc_bundle.tgz"
base64 -d > "$BUNDLE_TGZ" <<'BUNDLE_B64_EOF'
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
8/R5+nzKz/8DFbhnVgDwAAA=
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
  if ! "$ROCINFO" 2>/dev/null | grep -qi 'gfx1100'; then
    echo "FATAL: 预检发现当前 GPU 不是 gfx1100（W7900D/RX7900）。本包只针对 Radeon gfx1100 编译。" >&2
    "$ROCINFO" 2>/dev/null | grep -i 'Name:' | head -n 10 >&2 || true
    flush_logs
    exit 11
  fi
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
    for SRC_URL in \
      "https://gh-proxy.com/https://github.com/lkjhg10576/qwen4-radeon/releases/download/assets/llama-master.tar.gz" \
      "https://github.com/lkjhg10576/qwen4-radeon/releases/download/assets/llama-master.tar.gz" \
      "https://gh-proxy.com/https://raw.githubusercontent.com/lkjhg10576/qwen4-radeon/main/llama-master.tar.gz" \
      "https://raw.githubusercontent.com/lkjhg10576/qwen4-radeon/main/llama-master.tar.gz"; do
      rm -rf "$LLAMA_SRC.tmp"
      mkdir -p "$LLAMA_SRC.tmp"
      report "Fetching llama.cpp source from $SRC_URL ..."
      if curl -fL --connect-timeout 8 --max-time 300 "$SRC_URL" -o "$BUILD_ROOT/llama-master.tar.gz" \
         && echo "8571294573368625ca1bf7918edb6918d9f3cea8fe0a561422870726bef4dc33  $BUILD_ROOT/llama-master.tar.gz" | sha256sum -c - \
         && tar -xzf "$BUILD_ROOT/llama-master.tar.gz" --strip-components=1 -C "$LLAMA_SRC.tmp" \
         && [ -f "$LLAMA_SRC.tmp/CMakeLists.txt" ]; then
        mv "$LLAMA_SRC.tmp" "$LLAMA_SRC"
        SRC_OK=1
        report "llama.cpp master source fetched (SHA256 verified) from $SRC_URL"
        break
      fi
    done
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
  if "$LLAMA_BUILD/bin/llama-server" --help 2>&1 | grep -q -- "--spec-type" || [ "${ENABLE_MTP}" != "1" ]; then
    NEED_BUILD=0
  fi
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

setsid env RC_RUN_DIR="$RUN_DIR" LLAMA_SERVER_BIN="$LLAMA_SERVER_BIN"setsid env RC_RUN_DIR="$RUN_DIR" LLAMA_SERVER_BIN="$LLAMA_SERVER_BIN" \
  LLAMA_MODEL_FILE="$MAIN_GGUF" QWEN4_API_KEY="$API_KEY" \
  MAX_MODEL_LEN="$MAX_MODEL_LEN" PARALLEL_SLOTS="$PARALLEL_SLOTS" \
  ENABLE_MTP="$ENABLE_MTP" MTP_DRAFT_MAX="$MTP_DRAFT_MAX" LOCAL_API_PORT="$LOCAL_API_PORT" \
  STATUS_URL="" \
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

# Public path check via VPS relay
pub_code = 0
try:
    with req("http://183.66.27.20:31601/v1/models", timeout=20) as r:
        pub_code = r.status
        print("PUBLIC /v1/models:", r.read().decode()[:200])
except Exception as e:
    print("WARNING: public URL check failed:", e)
if pub_code == 200:
    print("PUBLIC_API_VERIFIED: http://183.66.27.20:31601/v1 reachable end-to-end!")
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
