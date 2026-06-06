# Agent Instructions: Setting Up DeepSeek for Codex

## TL;DR — Just run the script

```bash
DEEPSEEK_API_KEY="<user-key>" bash setup.sh
```

That's it. Read below only if the script fails.

---

## What this does

Newer Codex (>=0.81.0) only supports `wire_api = "responses"` (OpenAI Responses API). DeepSeek only provides Chat Completions API. `deepseek2responses` runs a local proxy (`127.0.0.1:19199`) that translates between the two protocols.

## If setup.sh fails

### 1. Python too old (< 3.12)

```bash
brew install python@3.13
```

### 2. pipx not in PATH after install

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### 3. models.py patch didn't apply

The path changes per Python version. Find it dynamically:

```bash
SITE_PKGS=$(find "$HOME/.local/pipx/venvs/deepseek2responses" -path "*/site-packages/deepseek2responses" -type d 2>/dev/null | head -1)
MODELS_PY="$SITE_PKGS/models.py"
find "$SITE_PKGS" -name "__pycache__" -exec rm -rf {} + 2>/dev/null
find "$SITE_PKGS" -name "*.pyc" -delete 2>/dev/null
# macOS
sed -i '' 's/"minimal", "low", "medium", "high"/"minimal", "low", "medium", "high", "xhigh", "max"/' "$MODELS_PY"
# Linux (if macOS sed fails)
# sed -i 's/"minimal", "low", "medium", "high"/"minimal", "low", "medium", "high", "xhigh", "max"/' "$MODELS_PY"
```

Verify:
```bash
grep "effort:" "$MODELS_PY"
# Expected: effort: Optional[Literal["minimal", "low", "medium", "high", "xhigh", "max"]] = "medium"
```

### 4. Proxy not starting

```bash
export DEEPSEEK_API_KEY="<key>"
pkill -f deepseek2responses 2>/dev/null
nohup deepseek2responses --no-auth > ~/.codex/deepseek2responses.log 2>&1 &
sleep 2
curl -s http://127.0.0.1:19199/v1/models
# Should return model list with deepseek entries
```

### 5. Codex config not applied

Manually edit `~/.codex/config.toml`:

```toml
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
```

And `~/.codex/auth.json` must have `"OPENAI_API_KEY": "deepseek"` (non-null, value doesn't matter).

## Reasoning effort mapping

| Codex UI | Config value | DeepSeek behavior |
|----------|-------------|-------------------|
| Low | `low` | mapped to `high` |
| Medium | `medium` | mapped to `high` |
| High | `high` | `high` (default) |
| X-High | `xhigh` | `max` (strongest) |

DeepSeek only has two real levels. It maps other values server-side.

## macOS LaunchAgent

Template at `com.deepseek2responses.plist` in this repo. Replace `REPLACE_USER` and `REPLACE_WITH_YOUR_DEEPSEEK_API_KEY`, copy to `~/Library/LaunchAgents/`, then `launchctl load`.
