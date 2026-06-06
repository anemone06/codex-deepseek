# Codex + DeepSeek

在 Codex app 中使用 DeepSeek 模型，一键配置。

## 原理

新版 Codex（≥0.81.0）强制使用 Responses API（`wire_api = "responses"`），但 DeepSeek 只有 Chat Completions API。`deepseek2responses` 在本机起一个代理（默认 `127.0.0.1:19199`），把 Responses API 请求翻译成 DeepSeek 能理解的格式。

```
Codex → POST /v1/responses → 本地代理 → POST /v1/chat/completions → DeepSeek
Codex ← SSE 响应 ← 本地代理 ← SSE 响应 ← DeepSeek
```

## 快速开始

```bash
# 1. 安装 deepseek2responses
brew install pipx
pipx ensurepath
pipx install deepseek2responses

# 2. 设置你的 DeepSeek API Key 并启动代理
export DEEPSEEK_API_KEY="你的DeepSeek-API-Key"
deepseek2responses --no-auth &

# 3. 修补代理，支持 xhigh/max 推理档位 (可选，如果只用 high 可跳过)
MODELS_PY=$(python3 -c "import deepseek2responses; print(deepseek2responses.__file__)" 2>/dev/null)
MODELS_DIR=$(dirname "$MODELS_PY")
find "$MODELS_DIR" -name "*.pyc" -delete
find "$MODELS_DIR" -name "__pycache__" -exec rm -rf {} + 2>/dev/null
sed -i '' 's/"minimal", "low", "medium", "high"/"minimal", "low", "medium", "high", "xhigh", "max"/' "$MODELS_PY"

# 4. 配置 Codex (~/.codex/config.toml)
# model_provider = "custom"
# model = "deepseek-v4-pro"
# model_reasoning_effort = "xhigh"
#
# [model_providers.custom]
# name = "DeepSeek"
# base_url = "http://127.0.0.1:19199/v1"
# wire_api = "responses"
# requires_openai_auth = true
# request_max_retries = 1

# 5. 设置 auth (~/.codex/auth.json，OPENAI_API_KEY 设为 "deepseek")

# 6. 打开 Codex
```

## 推理强度映射

Codex 四档 → DeepSeek 实际行为：

| Codex 档位 | 传入值 | DeepSeek 实际 |
|-----------|--------|-------------|
| 低 | `low` | `high`（默认） |
| 中 | `medium` | `high`（默认） |
| 高 | `high` | `high`（默认） |
| 超高 | `xhigh` | `max`（最强） |

DeepSeek 只有两个有效推理档位，低/中/高实际效果一致。

## 开机自启 (macOS)

```bash
cp com.deepseek2responses.plist ~/Library/LaunchAgents/
# 编辑 plist，把 DEEPSEEK_API_KEY 改成你的 key
launchctl load ~/Library/LaunchAgents/com.deepseek2responses.plist
```

## 故障排查

- **422 Unprocessable Entity (reasoning effort)**: 代理没打补丁，执行步骤 3
- **代理没响应**: `lsof -i :19199` 检查端口，`pkill -f deepseek2responses` 后重启动
- **Codex 连接不上代理**: 确保代理在 Codex 启动前已运行。可以试试先开 VPN → 启动 Codex → 关 VPN 的技巧
