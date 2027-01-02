#!/usr/bin/env bash
# prepare-candidate.sh — put a model or an oMLX version on the Studio, ready for a test window.
# Nothing running is touched: no model is loaded or unloaded and no server restarts.
#
#   scripts/prepare-candidate.sh model <hf-org/repo> [--dry-run]   -> ~/opt/models/mlx/<repo>
#   scripts/prepare-candidate.sh omlx <version, e.g. 0.8.9>        -> ~/opt/omlx/v<version>-wheel
#
# model: reads the file list and sizes from Hugging Face, refuses when the disk would drop under
# KEEP_FREE_GB (default 50), downloads (a second run resumes), then checks every file's size. Use only builds from
# the vendor, lmstudio-community, ggml-org, mlx-community or unsloth (section 6, step 1).
# omlx: installs the release's prebuilt package, which carries the native kernels, in its own folder beside older
# versions, and checks that all kernels are available. STUDIO_HOST (default mac-studio) picks the machine.
set -euo pipefail
WHAT="${1:?model|omlx}"; ID="${2:?a Hugging Face repo, or an oMLX version}"; DRY="${3:-}"; HOST="${STUDIO_HOST:-mac-studio}"
KEEP="${KEEP_FREE_GB:-50}"
log() { echo "$(date -u +%FT%TZ) pid=$$ ev=$1 ${*:2}" >&2; }
fail() { log error "msg=\"$1\" fix=\"$2\""; exit 2; }
case "$WHAT" in
  model)
    [[ "$ID" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || fail "not a Hugging Face repo: $ID" "use org/name"
    case "${ID%%/*}" in lmstudio-community|ggml-org|mlx-community|unsloth) ;; *) log note "msg=\"${ID%%/*} is not one of the usual converters: fine for the vendor's own org, otherwise choose another build\"" ;; esac
    LIST="$(curl -fsS "https://huggingface.co/api/models/$ID?blobs=true" | python3 -I -c '
import json,sys
for f in json.load(sys.stdin)["siblings"]:
    n=f["rfilename"]
    if n.startswith("/") or ".." in n.split("/") or any(ord(c)<33 for c in n): sys.exit("unsafe file name in the repo")
    print(f.get("size") or 0, n)')" || fail "could not read the file list of $ID" "check the name on huggingface.co"
    GB=$(echo "$LIST" | awk '{s+=$1} END {printf "%d", s/1e9+1}'); DIR="opt/models/mlx/${ID#*/}"
    FREE=$(ssh "$HOST" "df -k ~ | tail -1" | awk '{printf "%d", $4*1024/1e9}')
    HAVE=$(ssh "$HOST" "du -sk ~/$DIR 2>/dev/null || echo 0" | awk '{printf "%d", $1*1024/1e9}')
    log plan "repo=$ID size_gb=$GB already_gb=$HAVE free_gb=$FREE dir=~/$DIR"
    [ $((FREE - GB + HAVE)) -ge "$KEEP" ] || fail "only $FREE GB free; $ID needs $GB and $KEEP must stay free" "free space on $HOST, or set KEEP_FREE_GB"
    [ "$DRY" != "--dry-run" ] || exit 0
    log download_start "repo=$ID"
    ssh -o ServerAliveInterval=30 "$HOST" "mkdir -p ~/$DIR && ~/.local/bin/uvx --from huggingface_hub hf download '$ID' --local-dir ~/$DIR --max-workers 4 >/tmp/prepare-${ID#*/}.log 2>&1" \
      || fail "the download stopped" "run the same command again, it resumes; log on $HOST: /tmp/prepare-${ID#*/}.log"
    echo "$LIST" | ssh "$HOST" "cd ~/$DIR && while read -r s n; do [ \"\$(stat -f %z \"\$n\" 2>/dev/null)\" = \"\$s\" ] || { echo \"wrong size: \$n\"; bad=1; }; done; [ -z \"\${bad:-}\" ]" \
      || fail "some files have the wrong size" "run the same command again"
    log download_ok "repo=$ID size_gb=$GB" ;;
  omlx)
    [[ "$ID" =~ ^[0-9]+\.[0-9]+\.[0-9]+[a-z0-9.]*$ ]] || fail "not a version: $ID" "e.g. 0.8.9"
    W="omlx-$ID-cp312-cp312-macosx_15_0_universal2.whl"
    log install_start "omlx=$ID"
    ssh "$HOST" "set -e; d=~/opt/omlx/v$ID-wheel; mkdir -p \$d; cd \$d; [ -f $W ] || curl -fsSL -o $W https://github.com/jundot/omlx/releases/download/v$ID/$W
      [ -x .venv/bin/python ] || ~/.local/bin/uv venv -q -p 3.12 .venv; ~/.local/bin/uv pip install -q -p .venv/bin/python ./$W
      .venv/bin/python -c 'from omlx.custom_kernels import native_kernel_status as s; import omlx; print(s())'" || fail "oMLX $ID did not install" "read the lines above"
    log install_ok "omlx=$ID bin=~/opt/omlx/v$ID-wheel/.venv/bin/omlx" ;;
  *) fail "unknown kind $WHAT" "use model or omlx" ;;
esac
