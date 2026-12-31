#!/usr/bin/env bash
# Local AI agent for Termux: Ollama + Pi
# Usage:  bash setup.sh                      (agent works in the current folder)
#         MODEL=name:tag bash setup.sh       (choose your own model)
set -euo pipefail
die() { echo "ERROR: $*" >&2; exit 1; }
say() { echo; echo "==> $*"; }

command -v pkg >/dev/null || die "This script is for Termux on Android."
WORKDIR="$PWD"

ram=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
free=$(df -Pk "$HOME" | awk 'NR==2 {print int($4/1024)}')
if   [ "$ram" -ge 7000 ]; then auto=qwen3:4b;   ctx=8192; need=5000
elif [ "$ram" -ge 5000 ]; then auto=qwen3:1.7b; ctx=8192; need=4000
else                           auto=qwen3:0.6b; ctx=4096; need=2500
fi
MODEL="${MODEL:-$auto}"
say "RAM ${ram} MB, free storage ${free} MB. Model: $MODEL"
[ "$ram" -ge 2500 ] || echo "Warning: low RAM, the agent may be very slow or crash."
[ "$free" -ge "$need" ] || die "Need about ${need} MB of free storage."

say "Installing packages"
pkg update -y
pkg upgrade -y -o Dpkg::Options::="--force-confold"
pkg install -y nodejs ollama curl
npm install -g --allow-scripts=protobufjs @earendil-works/pi-coding-agent@latest
hash -r
pi --version || die "Pi did not start."

up() { curl -sf http://localhost:11434/api/version >/dev/null; }
if ! up; then
  say "Starting Ollama"
  OLLAMA_CONTEXT_LENGTH=$ctx nohup ollama serve >"$HOME/ollama.log" 2>&1 &
  for _ in $(seq 30); do up && break; sleep 1; done
  up || die "Ollama did not start. See ~/ollama.log"
fi

say "Downloading $MODEL (use Wi-Fi)"
ollama pull "$MODEL"

say "Configuring Pi"
mkdir -p "$HOME/.pi/agent"
CFG="$HOME/.pi/agent/models.json"
[ -f "$CFG" ] && cp "$CFG" "$CFG.bak.$(date +%s)"
CFG="$CFG" MODEL="$MODEL" node <<'JS'
const fs = require('fs');
const { CFG, MODEL } = process.env;
const c = fs.existsSync(CFG) ? JSON.parse(fs.readFileSync(CFG, 'utf8')) : {};
c.providers ??= {};
const old = c.providers.ollama?.models ?? [];
c.providers.ollama = {
  ...c.providers.ollama,
  baseUrl: 'http://localhost:11434/v1',
  api: 'openai-completions',
  apiKey: 'ollama',
  models: [...old.filter(m => m.id !== MODEL), { id: MODEL }],
};
fs.writeFileSync(CFG, JSON.stringify(c, null, 2));
JS

say "Ready. Pi can run commands in $WORKDIR without asking, so keep backups."
cd "$WORKDIR"
exec pi --provider ollama --model "$MODEL"
