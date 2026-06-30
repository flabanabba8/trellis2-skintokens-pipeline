#!/usr/bin/env bash
# image -> (TRELLIS.2) textured GLB -> (SkinTokens) rigged GLB
#
# Usage:
#   bash run.sh INPUT_IMAGE OUTPUT_RIGGED_GLB [RESOLUTION]
#   bash run.sh examples/cat.png outputs/cat_rigged.glb 1024
#
# RESOLUTION (TRELLIS.2 tier): 512 | 1024 (default) | 1024_cascade | 1536_cascade
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENDOR="$REPO/vendor"

IN="${1:?need INPUT_IMAGE}"
OUT="${2:?need OUTPUT_RIGGED_GLB}"
RES="${3:-1024}"
IN="$(readlink -f "$IN")"
mkdir -p "$REPO/outputs"
OUT="$(mkdir -p "$(dirname "$OUT")"; cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
SHAPE_GLB="$REPO/outputs/_shape.glb"

echo "============================================================"
echo " Stage 1/2: TRELLIS.2  image -> textured GLB"
echo " in : $IN"
echo " out: $SHAPE_GLB   (res=$RES)"
echo "============================================================"
(
  source "$(conda info --base)/etc/profile.d/conda.sh"
  conda activate trellis2
  python "$REPO/scripts/t2_image_to_glb.py" --input "$IN" --output "$SHAPE_GLB" --resolution "$RES"
)

echo "============================================================"
echo " Stage 2/2: SkinTokens  GLB -> rigged GLB"
echo " in : $SHAPE_GLB"
echo " out: $OUT"
echo "============================================================"
(
  cd "$VENDOR/SkinTokens"
  # shellcheck disable=SC1091
  source .venv/bin/activate
  # --use_transfer keeps the TRELLIS.2 texture + scale on the rigged result
  python demo.py --input "$SHAPE_GLB" --output "$OUT" --use_transfer
)

echo
echo "DONE -> $OUT"
echo "Open in Blender or https://gltf-viewer.donmccurdy.com to check the armature."
