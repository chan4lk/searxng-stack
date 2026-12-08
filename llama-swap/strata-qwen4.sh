#!/bin/bash
# Strata's Qwen4-35B-A3B Ultra (github.com/Niko1221/Strata, MIT; packs strata-engine/Qwen4-35B-A3B-Strata) for
# llama-swap: loopback port $1, no key of its own (llama-swap checks the key). The model, its Metal engine and the run
# config come from `strata launch --family qwen4-35b-a3b --model ultra --context 128k` (128K context, MTP, vision).
# The config names the terminal folder (cwd), so a Strata upgrade that rewrites it moves this along.
cfg=$HOME/.local/share/strata/install/strata-qwen4-35b-a3b-ultra.json
dir=$(sed -n 's/.*"cwd": *"\([^"]*\)".*/\1/p' "$cfg" | head -1)
[ -x "$dir/python/bin/python3" ] || { echo "strata-qwen4.sh: no Strata terminal in '$dir' (from $cfg)" >&2; exit 1; }
cd "$dir" && exec python/bin/python3 -m serve.server --engine strata --config "$cfg" \
  --host 127.0.0.1 --port "$1" --no-api-key
