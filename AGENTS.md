# Agent Instructions: Setting Up DeepSeek for Codex

## Objective

Configure Codex app to use DeepSeek models via a local protocol-translation proxy (`deepseek2responses`).

## Background

Newer Codex (≥0.81.0) only supports `wire_api = "responses"` (OpenAI Responses API). DeepSeek only provides Chat Completions API (`/v1/chat/completions`). The proxy bridges the two.

## Prerequisites Check

Before anything, verify:
```bash
which brew          # macOS package manager
python3 --version   # must be ≥3.12 for deepseek2responses
```

If Python <3.12, install via brew:
```bash
brew install python@3.13
```

## Step-by-step Setup

### 1. Install Proxy

```bash
# Install pipx if missing
brew install pipx
pipx ensurepath
export PATH="$HOME/.local/bin:$PATH"

# Install the proxy
pipx install deepseek2responses
```

### 2. Patch the Proxy (Critical)

deepseek2responses validates `reasoning.effort` against a limited literal type that rejects `xhigh` and `max`. Patch it:

```bash
MODELS_PY="/Users/$USER/.local/pipx/venvs/deepseek2responses/lib/python3.14/site-packages/deepseek2responses/models.py"
# Clear Python cache first
find "$(dirname "$MODELS_PY")" -name "__pycache__" -exec rm -rf {} + 2>/dev/null
find "$(dirname "$MODELS_PY")" -name "*.pyc" -delete 2>/dev/null
# Add xhigh and max to the allowed effort values
sed -i '' 's/"minimal", "low", "medium", "high"/"minimal", "low", "medium", "high", "xhigh", "max"/' "$MODELS_PY"
```

Verify the patch:
```bash
grep "effort:" "$MODELS_PY"
# Expected: effort: Optional[Literal["minimal", "low", "medium", "high", "xhigh", "max"]] = "medium"
```

### 3. Start Proxy

```bash
export DEEPSEEK_API_KEY="<USER_DEEPSEEK_API_KEY>"
nohup deepseek2responses --no-auth > ~/.codex/deepseek2responses.log 2>&1 &
```

Verify it's running:
```bash
curl -s http://127.0.0.1:19199/v1/models
# Should return: {"object":"list","data":[{"id":"deepseek-v4-pro",...},{"id":"deepseek-v4-flash",...}]}
```

### 4. Configure Codex

Edit `~/.codex/config.toml`, ensure these top-level keys exist:
```toml
model_provider = "custom"
model = "deepseek-v4-pro"
model_reasoning_effort = "xhigh"
personality = "pragmatic"
disable_response_storage = true
model_catalog_json = "/Users/$USER/.codex/cc-switch-model-catalog.json"
```

Under `[model_providers.custom]`:
```toml
[model_providers.custom]
name = "DeepSeek"
base_url = "http://127.0.0.1:19199/v1"
wire_api = "responses"
requires_openai_auth = true
request_max_retries = 1
```

Edit `~/.codex/auth.json`, set:
```json
"OPENAI_API_KEY": "deepseek"
```
(The proxy doesn't validate this value; it just needs to be non-null.)

### 5. Set Up LaunchAgent (macOS, for persistence across reboots)

Create `~/Library/LaunchAgents/com.deepseek2responses.plist`:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.deepseek2responses</string>
    <key>ProgramArguments</key>
    <array>
        <string>/Users/$USER/.local/bin/deepseek2responses</string>
        <string>--no-auth</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict>
        <key>DEEPSEEK_API_KEY</key>
        <string><USER_DEEPSEEK_API_KEY></string>
        <key>PATH</key>
        <string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string>
    </dict>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>/Users/$USER/.codex/deepseek2responses.log</string>
    <key>StandardErrorPath</key>
    <string>/Users/$USER/.codex/deepseek2responses.log</string>
</dict>
</plist>
```

Replace `<USER_DEEPSEEK_API_KEY>` and `$USER` with actual values.

Load it:
```bash
launchctl load ~/Library/LaunchAgents/com.deepseek2responses.plist
```

### 6. Model Catalog (Optional)

If the user has CC Switch or a custom model catalog at `~/.codex/cc-switch-model-catalog.json`, ensure it has entries for `deepseek-v4-pro` and `deepseek-v4-flash` with `context_window: 1000000` and appropriate `supported_reasoning_levels`.

## Reasoning Effort Mapping

| Codex UI | Config value | DeepSeek behavior |
|----------|-------------|-------------------|
| 低 (Low) | `low` | `high` (default) |
| 中 (Medium) | `medium` | `high` (default) |
| 高 (High) | `high` | `high` (default) |
| 超高 (X-High) | `xhigh` | `max` (maximum) |

DeepSeek only has two effective reasoning levels: `high` and `max`. It maps other values server-side.

## Troubleshooting

- **422 on reasoning.effort**: The models.py patch wasn't applied OR Python bytecode cache wasn't cleared. Clear `__pycache__` and `*.pyc`, kill and restart the proxy.
- **Proxy not responding**: Check `lsof -i :19199`. If dead, restart with step 3.
- **Codex can't reach proxy**: macOS may block localhost connections. Try: enable VPN → start Codex → disable VPN.
- **API key errors**: Ensure DEEPSEEK_API_KEY is set in the LaunchAgent plist or exported in the shell before starting the proxy.
