#!/bin/bash
set -e

echo "=== Codex + DeepSeek 一键配置 ==="
echo ""

# ---- 检查 API Key ----
if [ -z "$DEEPSEEK_API_KEY" ]; then
    read -rsp "请输入 DeepSeek API Key: " DEEPSEEK_API_KEY
    echo ""
fi

# ---- 检查基本依赖 ----
command -v brew >/dev/null 2>&1 || { echo "需要先安装 Homebrew: https://brew.sh"; exit 1; }

PYTHON_VER=$(python3 -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>/dev/null || echo "0.0")
if [ "$(echo "$PYTHON_VER < 3.12" | bc)" = "1" ]; then
    echo "Python 版本 $PYTHON_VER < 3.12，安装 Python 3.13..."
    brew install python@3.13
fi

# ---- 安装 pipx 和 deepseek2responses ----
command -v pipx >/dev/null 2>&1 || brew install pipx
pipx ensurepath
export PATH="$HOME/.local/bin:$PATH"

echo "安装 deepseek2responses..."
pipx install deepseek2responses 2>/dev/null || echo "deepseek2responses 已安装"

# ---- 修补代理 ----
MODELS_PY="$HOME/.local/pipx/venvs/deepseek2responses/lib/python3.14/site-packages/deepseek2responses/models.py"
if [ -f "$MODELS_PY" ]; then
    find "$(dirname "$MODELS_PY")" -name "__pycache__" -exec rm -rf {} + 2>/dev/null
    find "$(dirname "$MODELS_PY")" -name "*.pyc" -delete 2>/dev/null
    sed -i '' 's/"minimal", "low", "medium", "high"/"minimal", "low", "medium", "high", "xhigh", "max"/' "$MODELS_PY"
    echo "代理已修补，支持 xhigh/max 推理档位"
fi

# ---- 安装 LaunchAgent ----
mkdir -p "$HOME/Library/LaunchAgents"
sed "s|REPLACE_USER|$USER|g; s|REPLACE_WITH_YOUR_DEEPSEEK_API_KEY|$DEEPSEEK_API_KEY|g" \
    "$(dirname "$0")/com.deepseek2responses.plist" > "$HOME/Library/LaunchAgents/com.deepseek2responses.plist"

# 杀掉旧进程
pkill -f deepseek2responses 2>/dev/null || true
sleep 1

# 加载 LaunchAgent
launchctl unload "$HOME/Library/LaunchAgents/com.deepseek2responses.plist" 2>/dev/null || true
launchctl load "$HOME/Library/LaunchAgents/com.deepseek2responses.plist"
sleep 2

# ---- 验证 ----
if curl -s http://127.0.0.1:19199/v1/models | grep -q deepseek; then
    echo "✓ 代理已启动，运行正常"
else
    echo "✗ 代理启动失败，查看日志: ~/.codex/deepseek2responses.log"
    exit 1
fi

# ---- 提示配置 Codex ----
echo ""
echo "=== 代理已就绪 ==="
echo "接下来需要手动配置 Codex："
echo ""
echo "1. 编辑 ~/.codex/config.toml，添加:"
echo ""
echo "   model_provider = \"custom\""
echo "   model = \"deepseek-v4-pro\""
echo "   model_reasoning_effort = \"xhigh\""
echo ""
echo "   [model_providers.custom]"
echo "   name = \"DeepSeek\""
echo "   base_url = \"http://127.0.0.1:19199/v1\""
echo "   wire_api = \"responses\""
echo "   requires_openai_auth = true"
echo "   request_max_retries = 1"
echo ""
echo "2. 编辑 ~/.codex/auth.json，设置:"
echo '   "OPENAI_API_KEY": "deepseek"'
echo ""
echo "3. 打开 Codex，顶部应显示 model: deepseek-v4-pro"
echo ""
echo "完成！"
