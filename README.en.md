# CLIProxyAPI System Prompt Injection Patch

A reusable patch for [`router-for-me/CLIProxyAPI`](https://github.com/router-for-me/CLIProxyAPI) that injects a local `system_prompt.txt` into the highest-priority position for the three main conversational API styles:

- OpenAI Chat Completions: `POST /v1/chat/completions`
- OpenAI Responses / Codex: `POST /v1/responses`
- Anthropic Messages / Claude Code: `POST /v1/messages` and `/v1/messages?beta=true`

The goal is protocol-aware injection: each API format gets the prompt at the real front of its own instruction stack, instead of blindly adding another user/developer message.

## Why this exists

Different clients send different request shapes:

- Chat Completions uses `messages`; the strongest visible position is `messages[0]` with `role=system`.
- Responses/Codex uses top-level `instructions`; injecting into `input[0]` can later be translated into a lower-priority message, so the patch prepends to `instructions`.
- Claude Code uses Anthropic top-level `system`; the patch prepends a text block before Claude Code's own `system[0]`.

## Behavior

### `/v1/chat/completions`

Prepends:

```json
{"role": "system", "content": "<system_prompt.txt>"}
```

to the `messages` array.

### `/v1/responses`

Turns:

```json
{"instructions": "Original Codex instructions"}
```

into:

```text
<system_prompt.txt>

Original Codex instructions
```

### `/v1/messages`

For Anthropic/Claude Code list-style system:

```json
"system": [
  {"type": "text", "text": "Original system[0]"}
]
```

becomes:

```json
"system": [
  {"type": "text", "text": "<system_prompt.txt>"},
  {"type": "text", "text": "Original system[0]"}
]
```

String and missing `system` are also handled.

## Config

Add this to `config.yaml`:

```yaml
system-prompt:
  enabled: true
  mode: prepend
  file: "/path/to/system_prompt.txt"
  max-chars: 20000
```

`system_prompt.txt` is read on each request, so you can update the file without rebuilding. Depending on how the main project loads config, a service restart may be needed after changing the YAML block.

## Files changed in CLIProxyAPI

- `internal/config/sdk_config.go`
- `internal/config/system_prompt.go`
- `internal/config/system_prompt_test.go`
- `sdk/api/handlers/openai/openai_handlers.go`
- `sdk/api/handlers/openai/openai_responses_handlers.go`
- `sdk/api/handlers/claude/code_handlers.go`
- `config.example.yaml`

## Apply

From a clean CLIProxyAPI checkout:

```bash
git clone https://github.com/router-for-me/CLIProxyAPI.git
cd CLIProxyAPI
# use the patch file from this repo
bash /path/to/cliproxyapi-system-prompt-injection/scripts/apply-patch.sh /path/to/system-prompt-injection.patch
```

Or manually:

```bash
git apply /path/to/system-prompt-injection.patch
```

## Test

```bash
export PATH=/usr/local/go/bin:$PATH
go test ./internal/config/ -run 'TestInject(SystemPrompt|ResponsesSystemPrompt|ClaudeSystemPrompt)' -v
go build -o cli-proxy-api.patched ./cmd/server
```

## Deploy example

```bash
systemctl --user stop cliproxyapi.service
cp ~/cliproxyapi/cli-proxy-api ~/cliproxyapi/cli-proxy-api.bak.$(date +%Y%m%d%H%M%S)
cp ./cli-proxy-api.patched ~/cliproxyapi/cli-proxy-api
chmod +x ~/cliproxyapi/cli-proxy-api
systemctl --user start cliproxyapi.service
systemctl --user is-active cliproxyapi.service
```

## Verify

Enable request logs in CLIProxyAPI:

```yaml
request-log: true
logging-to-file: true
```

Then inspect `~/.cli-proxy-api/logs/`:

- `v1-chat-completions-*.log`: `API REQUEST 1` should have `messages[0].role == "system"` and content starting with your prompt.
- `v1-responses-*.log`: `API REQUEST 1.instructions` should start with your prompt.
- `v1-messages-*.log`: upstream may be translated, but the first system/developer-equivalent content should start with your prompt.

## Not covered by this patch

- Legacy `POST /v1/completions`
- Gemini `POST /v1beta/models/*generateContent`
- Gemini CLI internal `POST /v1internal:method`
- Token counting endpoints such as `/v1/messages/count_tokens`
- Image/video/model/management endpoints


---

## Disclaimer

This project only provides a reusable CLIProxyAPI system prompt injection patch for learning, research, self-hosted configuration, and downstream development.

This repository does not include the author's real private system prompt, credentials, access tokens, API keys, OAuth tokens, or other sensitive local configuration.

Users must provide their own `system_prompt.txt` and are responsible for its content, usage, compatibility, and runtime effects.

This patch changes the prompt structure before requests are sent upstream. Test it carefully with your own clients, models, and routes before using it in production.

## Safety note for sharing

This repository intentionally does **not** include a real `system_prompt.txt`. Put your own prompt in a local file and point `system-prompt.file` to it.

---

## 2026-05-20 update

- Synced a later local fix: when a Responses-style payload is sent to `/v1/chat/completions` and CPA converts it to Chat Completions, the handler runs `InjectSystemPrompt` again after conversion.
- This prevents injection from being skipped when the original payload has no `messages` array.
- Verified against current upstream HEAD with `git apply --check`, the focused config tests, and `go build`.
