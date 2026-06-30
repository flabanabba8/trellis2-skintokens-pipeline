# trellis2-skintokens-pipeline

One image in, one **rigged GLB** out. A thin orchestration layer over two MIT-licensed
models:

```
image  --[TRELLIS.2]-->  textured GLB  --[SkinTokens / TokenRig]-->  rigged GLB
        (image-to-3D)                    (auto skeleton + skin weights)
```

- **TRELLIS.2-4B** (Microsoft) - https://github.com/microsoft/TRELLIS.2 - image-to-3D, O-Voxel, PBR.
- **SkinTokens / TokenRig** (VAST-AI) - https://github.com/VAST-AI-Research/SkinTokens - one-shot auto-rig.

> Heads-up (honesty): this repo was assembled from the upstream docs and verified APIs,
> but has **not been run end-to-end on a GPU** by the author. The two stages each work
> per their own repos; this is the glue + exact commands. Treat it as a strong scaffold,
> not a guaranteed one-click. Troubleshooting section below covers the likely snags.

## Why two environments
TRELLIS.2 wants torch 2.6 / CUDA 12.4; SkinTokens wants torch 2.7 / CUDA 12.8. They
**cannot share one env**, so each gets its own (conda for TRELLIS.2, uv venv for
SkinTokens) and we pass a `.glb` file between them.

## RunPod quickstart

1. **Pod**: a GPU with **>= 24 GB** (A100 80GB ideal; 4090/L40S 24GB works, keep TRELLIS.2
   at `--resolution 1024`, not 1536). Use a **CUDA 12.4 devel** template so `nvcc` is
   present (TRELLIS.2 compiles CUDA extensions). e.g. a `pytorch ... cuda12.4 devel` image.
2. **Disk**: at least **40 GB** free (TRELLIS.2-4B ~16 GB + SkinTokens ~1.6 GB + envs).
3. Clone and install (the install is the slow part - 15-40 min, mostly CUDA compiles):
   ```sh
   git clone https://github.com/flabanabba8/trellis2-skintokens-pipeline.git
   cd trellis2-skintokens-pipeline
   bash setup.sh
   ```
   If it dies mid-way, re-run a single stage: `bash setup.sh trellis2` or
   `bash setup.sh skintokens`.
4. Run it:
   ```sh
   bash run.sh examples/your_image.png outputs/rigged.glb
   ```
   First run also downloads the ~16 GB TRELLIS.2-4B weights from Hugging Face.

Output: `outputs/rigged.glb` - open in Blender or https://gltf-viewer.donmccurdy.com and
confirm there is an armature whose bones deform the mesh.

## Tuning (TRELLIS.2 stage)
`run.sh IMAGE OUT [RESOLUTION]` passes RESOLUTION through. More knobs on the wrapper:
```sh
conda activate trellis2
python scripts/t2_image_to_glb.py --input in.png --output outputs/_shape.glb \
  --resolution 1024 --seed 42 --decimation-target 500000 --texture-size 2048
```
- `--resolution`: `512` (fast draft) | `1024` (default) | `1024_cascade` | `1536_cascade` (max, most VRAM).
- `--no-remesh`: remesh is ON by default because clean topology gives the rigger better
  skin weights (poly count barely matters - SkinTokens re-decimates internally).
- `--no-preprocess`: skip auto background-removal if your image is already a clean cutout.

SkinTokens stage uses `demo.py --use_transfer` (keeps the texture + scale). For more, see
`vendor/SkinTokens/README.md` (flags: `--use_skeleton`, `--use_postprocess`, sampling knobs).

## Tips for the T-pose / rig-ready input
The rig is only as good as the mesh. Generate the source image in a neutral **T/A-pose**
with limbs clearly separated from the torso (fused limbs cause skin-weight bleeding).

## Troubleshooting
- **`nvcc: not found` / extensions fail to build**: you are on a runtime (not devel)
  image. Use a CUDA 12.4 **devel** template, or `export CUDA_HOME=/usr/local/cuda-12.4`.
- **`flash-attn` build hangs/fails**: it compiles against your torch+CUDA. On a clean
  12.4 devel box it works; otherwise grab a prebuilt wheel matching torch/cuda/cp311 from
  https://github.com/Dao-AILab/flash-attention/releases. For GPUs without flash-attn
  (e.g. V100), TRELLIS.2 supports `export ATTN_BACKEND=xformers` (install xformers).
- **CUDA OOM in TRELLIS.2**: drop `--resolution` to `1024` or `512`; the wrapper already
  sets `PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True`.
- **`conda: command not found`**: `setup.sh` auto-installs Miniconda to `~/miniconda3`;
  open a new shell or `source ~/miniconda3/etc/profile.d/conda.sh` then re-run.
- **SkinTokens "server fails to start"**: unset `http_proxy`/`https_proxy`.
- **Blender shows no transparency**: TRELLIS.2 GLB exports OPAQUE; connect the texture
  alpha to material opacity manually if needed.
- **Stage 2 can't find the shape GLB**: stage 1 writes `outputs/_shape.glb`; check stage 1
  actually finished (it prints `[t2] wrote ...`).

## Layout
```
setup.sh                  install both stages (or `setup.sh trellis2|skintokens`)
run.sh                    image -> rigged GLB (orchestrates both envs)
scripts/t2_image_to_glb.py  TRELLIS.2 CLI wrapper (custom glue)
vendor/TRELLIS.2/         cloned by setup.sh (conda env `trellis2`)
vendor/SkinTokens/        cloned by setup.sh (uv venv .venv)
outputs/                  results (_shape.glb intermediate, your rigged.glb)
```

## License
MIT (this glue). The vendored models keep their own MIT licenses. Check the
ArticulationXL/VRoid dataset terms before selling generated assets commercially.
