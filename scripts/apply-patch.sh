#!/usr/bin/env bash
set -euo pipefail
PATCH_FILE="${1:-system-prompt-injection.patch}"
if [ ! -f "$PATCH_FILE" ]; then
  echo "Patch file not found: $PATCH_FILE" >&2
  exit 1
fi
if [ ! -f go.mod ]; then
  echo "Run this from the root of a CLIProxyAPI checkout" >&2
  exit 1
fi
git apply --check "$PATCH_FILE"
git apply "$PATCH_FILE"
echo "Patch applied. Now run:"
echo "  go test ./internal/config/ -run 'TestInject(SystemPrompt|ResponsesSystemPrompt|ClaudeSystemPrompt)' -v"
echo "  go build -o cli-proxy-api.patched ./cmd/server"
