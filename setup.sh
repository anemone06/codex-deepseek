#!/bin/bash
set -e

echo "=== Codex + DeepSeek 一键配置 ==="

# ---- API Key ----
if [ -z "$DEEPSEEK_API_KEY" ]; then
    read -rsp "DeepSeek API Key: " DEEPSEEK_API_KEY
    echo ""
fi

# ---- 依赖 ----
command -v brew >/dev/null 2>&1 || { echo "需要 Homebrew: https://brew.sh"; exit 1; }

PYTHON_VER=$(python3 -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>/dev/null || echo "0.0")
PYTHON_MAJOR=$(echo "$PYTHON_VER" | cut -d. -f1)
PYTHON_MINOR=$(echo "$PYTHON_VER" | cut -d. -f2)
if [ "$PYTHON_MAJOR" -lt 3 ] 2>/dev/null || { [ "$PYTHON_MAJOR" -eq 3 ] && [ "$PYTHON_MINOR" -lt 12 ]; } 2>/dev/null; then
    echo "Python $PYTHON_VER < 3.12, 安装 Python 3.13..."
    brew install python@3.13
fi

command -v pipx >/dev/null 2>&1 || brew install pipx
pipx ensurepath
export PATH="$HOME/.local/bin:$PATH"

# ---- 平台检测 ----
case "$(uname -s)" in
    Darwin) SED_INPLACE=("sed" "-i" "") ;;
    Linux)  SED_INPLACE=("sed" "-i") ;;
    *)      echo "不支持的系统"; exit 1 ;;
esac

echo "安装 deepseek2responses..."
pipx install deepseek2responses 2>/dev/null || echo "  已安装"

# ---- 修补代理 ----
VENV_DIR=$(find "$HOME/.local/pipx/venvs/deepseek2responses" -maxdepth 0 2>/dev/null)
if [ -d "$VENV_DIR" ]; then
    SITE_PKGS=$(find "$VENV_DIR" -path "*/site-packages/deepseek2responses" -type d 2>/dev/null | head -1)
    MODELS_PY="$SITE_PKGS/models.py"
    if [ -f "$MODELS_PY" ]; then
        find "$SITE_PKGS" -name "__pycache__" -exec rm -rf {} + 2>/dev/null
        find "$SITE_PKGS" -name "*.pyc" -delete 2>/dev/null
        "${SED_INPLACE[@]}" 's/"minimal", "low", "medium", "high"/"minimal", "low", "medium", "high", "xhigh", "max"/' "$MODELS_PY"
        echo "已修补代理"
    fi
fi

# ---- LaunchAgent ----
mkdir -p "$HOME/Library/LaunchAgents"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
sed "s|REPLACE_USER|$USER|g; s|REPLACE_WITH_YOUR_DEEPSEEK_API_KEY|$DEEPSEEK_API_KEY|g" \
    "$SCRIPT_DIR/com.deepseek2responses.plist" > "$HOME/Library/LaunchAgents/com.deepseek2responses.plist"

pkill -f deepseek2responses 2>/dev/null || true
sleep 1
launchctl unload "$HOME/Library/LaunchAgents/com.deepseek2responses.plist" 2>/dev/null || true
launchctl load "$HOME/Library/LaunchAgents/com.deepseek2responses.plist"
sleep 2

# ---- 验证代理 ----
if curl -s http://127.0.0.1:19199/v1/models | grep -q deepseek; then
    echo "代理已启动"
else
    echo "代理启动失败: ~/.codex/deepseek2responses.log"
    exit 1
fi

# ---- Codex 配置 ----
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
mkdir -p "$CODEX_HOME"
CONFIG="$CODEX_HOME/config.toml"
AUTH="$CODEX_HOME/auth.json"

if [ ! -f "$CONFIG" ]; then
    cat > "$CONFIG" << 'TOML'
model_provider = "custom"
model = "deepseek-v4-pro"
model_reasoning_effort = "xhigh"
disable_response_storage = true

[model_providers.custom]
name = "DeepSeek"
base_url = "http://127.0.0.1:19199/v1"
wire_api = "responses"
requires_openai_auth = true
request_max_retries = 1
TOML
    echo "已创建 config.toml"
else
    cp "$CONFIG" "$CONFIG.backup.$(date +%s)"
    echo "已备份 config.toml"

    for key in model_provider model model_reasoning_effort disable_response_storage; do
        "${SED_INPLACE[@]}" "/^${key}[[:space:]]*=/d" "$CONFIG" 2>/dev/null
    done

    cat >> "$CONFIG" << 'TOML'

model_provider = "custom"
model = "deepseek-v4-pro"
model_reasoning_effort = "xhigh"
disable_response_storage = true
TOML

    if ! grep -q '\[model_providers.custom\]' "$CONFIG"; then
        cat >> "$CONFIG" << 'TOML'

[model_providers.custom]
name = "DeepSeek"
base_url = "http://127.0.0.1:19199/v1"
wire_api = "responses"
requires_openai_auth = true
request_max_retries = 1
TOML
    else
        "${SED_INPLACE[@]}" '/^\[model_providers.custom\]/,/^\[/{
            s|^base_url = .*|base_url = "http://127.0.0.1:19199/v1"|
            s|^wire_api = .*|wire_api = "responses"|
            s|^requires_openai_auth = .*|requires_openai_auth = true|
        }' "$CONFIG"
        if ! grep -q 'request_max_retries' "$CONFIG"; then
            "${SED_INPLACE[@]}" '/^\[model_providers.custom\]/a\
request_max_retries = 1' "$CONFIG"
        fi
    fi
    echo "已更新 config.toml"
fi

if [ -f "$AUTH" ]; then
    python3 -c "
import json
with open('$AUTH') as f:
    data = json.load(f)
data['OPENAI_API_KEY'] = 'deepseek'
with open('$AUTH', 'w') as f:
    json.dump(data, f, indent=2)
" 2>/dev/null || "${SED_INPLACE[@]}" 's/"OPENAI_API_KEY"[[:space:]]*:[[:space:]]*[^,}]*/"OPENAI_API_KEY": "deepseek"/' "$AUTH"
    echo "已更新 auth.json"
else
    printf '{"OPENAI_API_KEY": "deepseek"}\n' > "$AUTH"
    echo "已创建 auth.json"
fi

# ---- PATH ----
SHELL_RC="$HOME/.$(basename "$SHELL")rc"
[ ! -f "$SHELL_RC" ] && SHELL_RC="$HOME/.zshrc"
if ! grep -q '.local/bin' "$SHELL_RC" 2>/dev/null; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$SHELL_RC"
    echo "已添加 ~/.local/bin 到 PATH"
fi

echo ""
echo "=== 全部完成 ==="
echo "打开 Codex，顶部 model: deepseek-v4-pro 即成功"
echo "推理: xhigh => DeepSeek max 推理强度"
echo "日志: ~/.codex/deepseek2responses.log"
