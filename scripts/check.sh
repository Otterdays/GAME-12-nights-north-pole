#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

run_step() {
  local label="$1"
  shift
  echo "==> $label"
  "$@"
}

if [[ -f wally.toml && ! -d ServerPackages ]]; then
  if command -v wally >/dev/null 2>&1; then
    run_step "Wally install (ProfileStore)" wally install
  else
    echo "WARN: ServerPackages missing and wally not installed (run 'rokit install && wally install')"
  fi
fi

if command -v rojo >/dev/null 2>&1; then
  run_step "Rojo sourcemap" rojo sourcemap default.project.json --output sourcemap.json
else
  echo "SKIP: rojo not installed (run 'rokit install')"
fi

if command -v stylua >/dev/null 2>&1; then
  run_step "StyLua format check" stylua --check src scripts
else
  echo "SKIP: stylua not installed (run 'rokit install')"
fi

if command -v selene >/dev/null 2>&1; then
  run_step "Selene lint" selene src
else
  echo "SKIP: selene not installed (run 'rokit install')"
fi

if command -v luau-lsp >/dev/null 2>&1; then
  LSP_ARGS=(analyze)
  [[ -f sourcemap.json ]] && LSP_ARGS+=(--sourcemap=sourcemap.json)
  [[ -f globalTypes.d.luau ]] && LSP_ARGS+=(--defs=globalTypes.d.luau)
  run_step "luau-lsp analyze" luau-lsp "${LSP_ARGS[@]}" src
else
  echo "SKIP: luau-lsp not installed (run 'rokit install')"
fi

if command -v lune >/dev/null 2>&1; then
  run_step "Lune unit tests" lune run scripts/test
else
  echo "SKIP: lune not installed (run 'rokit install')"
fi

echo "All available checks passed."
