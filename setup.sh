#!/usr/bin/env bash
# Install both stages of the pipeline on a fresh RunPod box.
# Stage A: TRELLIS.2 (image -> 3D)  via its own conda setup.sh
# Stage B: SkinTokens (3D -> rigged) via a uv venv
#
# They have CONFLICTING torch/CUDA stacks (2.6/cu124 vs 2.7/cu128), so each lives in
# its own environment and we hand a GLB file between them.
#
# Usage:
#   bash setup.sh           # both stages
#   bash setup.sh trellis2  # only TRELLIS.2
#   bash setup.sh skintokens
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENDOR="$REPO/vendor"
WHICH="${1:-all}"
mkdir -p "$VENDOR"

echo "==> Prereqs"
command -v git >/dev/null || { echo "git is required"; exit 1; }
command -v nvcc >/dev/null || echo "WARNING: nvcc not on PATH. TRELLIS.2 compiles CUDA ext; use a *-devel image (CUDA 12.4 recommended)."

ensure_conda() {
  if ! command -v conda >/dev/null; then
    echo "==> conda not found; installing Miniconda to ~/miniconda3"
    curl -fsSL https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh -o /tmp/mc.sh
    bash /tmp/mc.sh -b -p "$HOME/miniconda3"
  fi
  source "$("$HOME/miniconda3/bin/conda" info --base 2>/dev/null || conda info --base)/etc/profile.d/conda.sh"
}

ensure_uv() {
  command -v uv >/dev/null || { echo "==> installing uv"; curl -LsSf https://astral.sh/uv/install.sh | sh; export PATH="$HOME/.local/bin:$PATH"; }
}

setup_trellis2() {
  echo "==> [A] TRELLIS.2"
  ensure_conda
  if [ ! -d "$VENDOR/TRELLIS.2" ]; then
    git clone -b main https://github.com/microsoft/TRELLIS.2.git --recursive "$VENDOR/TRELLIS.2"
  fi
  cd "$VENDOR/TRELLIS.2"
  # Creates conda env `trellis2` (pytorch 2.6.0 / CUDA 12.4) and builds the CUDA extensions.
  # This step is the slow/fragile one (15-40 min of compiling). If a flag fails, re-run
  # `. ./setup.sh --<that-flag>` alone to isolate it.
  . ./setup.sh --new-env --basic --flash-attn --nvdiffrast --nvdiffrec --cumesh --o-voxel --flexgemm
  echo "==> [A] done. (TRELLIS.2-4B weights ~16 GB download on first run.)"
}

setup_skintokens() {
  echo "==> [B] SkinTokens"
  ensure_uv
  if [ ! -d "$VENDOR/SkinTokens" ]; then
    git clone https://github.com/VAST-AI-Research/SkinTokens.git "$VENDOR/SkinTokens"
  fi
  cd "$VENDOR/SkinTokens"
  uv venv --python 3.11 .venv
  # shellcheck disable=SC1091
  source .venv/bin/activate
  uv pip install torch==2.7.0 torchvision==0.22.0 torchaudio==2.7.0 --index-url https://download.pytorch.org/whl/cu128
  uv pip install -r requirements.txt
  uv pip install flash-attn --no-build-isolation
  python download.py --model   # grabs ~1.6 GB of SkinTokens checkpoints
  deactivate
  echo "==> [B] done."
}

case "$WHICH" in
  all)        setup_trellis2; setup_skintokens ;;
  trellis2)   setup_trellis2 ;;
  skintokens) setup_skintokens ;;
  *) echo "usage: bash setup.sh [all|trellis2|skintokens]"; exit 1 ;;
esac

echo
echo "==> Setup complete. Run the pipeline with:"
echo "    bash run.sh examples/your_image.png outputs/rigged.glb"
