#!/usr/bin/env bash
# Per-fork bootstrap. Uploaded by the boxd-dev binary every time it runs,
# so the script always tracks the gem's version. Reads REPO_URL and
# REPO_NAME from the environment.

set -e
echo "[bootstrap] $(date +%T) starting"
cd ~

if [ -n "${REPO_URL:-}" ] && [ -n "${REPO_NAME:-}" ] && [ ! -d "$REPO_NAME" ]; then
  echo "[bootstrap] cloning $REPO_URL"
  git clone "$REPO_URL"
fi
[ -n "${REPO_NAME:-}" ] && cd "$REPO_NAME" || exit 0

# Prefer the project's own setup script if it ships one.
for s in script/bootstrap script/setup bin/setup; do
  if [ -x "$s" ]; then
    echo "[bootstrap] running $s"
    "$s"
    echo "[bootstrap] done."
    exit 0
  fi
done

# Ecosystem-default install per detected manifest.
if [ -f package.json ]; then
  if [ -f pnpm-lock.yaml ]; then
    command -v pnpm >/dev/null || sudo npm i -g pnpm
    pnpm install
  elif [ -f yarn.lock ]; then
    command -v yarn >/dev/null || sudo npm i -g yarn
    yarn install
  else
    npm install
  fi
fi
if [ -f Cargo.toml ]; then
  if ! command -v cargo >/dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
      | sh -s -- -y --default-toolchain stable --profile minimal
  fi
  . "$HOME/.cargo/env" 2>/dev/null || true
  cargo fetch
fi
if [ -f mix.exs ]; then
  if ! command -v mix >/dev/null; then
    sudo apt-get update -qq && sudo apt-get install -y elixir
  fi
  mix local.hex --force && mix local.rebar --force
  mix deps.get
fi
if [ -f Gemfile ]; then
  if ! command -v bundle >/dev/null; then
    sudo apt-get update -qq && sudo apt-get install -y ruby ruby-bundler
  fi
  bundle install
fi
if [ -f go.mod ] && command -v go >/dev/null; then
  go mod download
fi
if [ -f pyproject.toml ] || [ -f requirements.txt ]; then
  if ! command -v uv >/dev/null; then
    curl -LsSf https://astral.sh/uv/install.sh | sh
  fi
  export PATH="$HOME/.local/bin:$PATH"
  if [ -f pyproject.toml ]; then
    uv sync || true
  else
    uv pip install -r requirements.txt || pip install -r requirements.txt
  fi
fi
echo "[bootstrap] done."
