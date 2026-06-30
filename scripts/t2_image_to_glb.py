#!/usr/bin/env python3
"""
TRELLIS.2 image -> textured GLB, as a CLI (the upstream example.py hardcodes paths).

Runs inside the TRELLIS.2 conda env (`trellis2`). The `trellis2` and `o_voxel`
packages are installed by TRELLIS.2's own setup.sh, so this is importable once that
env is active. First run downloads the ~16 GB microsoft/TRELLIS.2-4B weights from HF.

API verified against microsoft/TRELLIS.2 example.py + trellis2_image_to_3d.py.run()
+ o_voxel.postprocess.to_glb() (commit read 2026-06-30).
"""
import os
os.environ.setdefault("OPENCV_IO_ENABLE_OPENEXR", "1")
os.environ.setdefault("PYTORCH_CUDA_ALLOC_CONF", "expandable_segments:True")  # saves VRAM

import argparse
from PIL import Image


def main():
    ap = argparse.ArgumentParser(description="TRELLIS.2 image -> textured GLB")
    ap.add_argument("--input", required=True, help="input image (png/jpg/webp)")
    ap.add_argument("--output", required=True, help="output .glb path")
    ap.add_argument("--resolution", default="1024",
                    choices=["512", "1024", "1024_cascade", "1536_cascade"],
                    help="quality/VRAM tier; 1024 is the balanced default, 512 is the draft tier")
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--decimation-target", type=int, default=500000,
                    help="target face count of the exported mesh")
    ap.add_argument("--texture-size", type=int, default=2048, help="baked texture resolution (px)")
    ap.add_argument("--no-remesh", action="store_true",
                    help="disable remeshing (remesh ON gives cleaner topology for rigging)")
    ap.add_argument("--no-preprocess", action="store_true",
                    help="skip auto background-removal/centering (use if image is already a clean cutout)")
    args = ap.parse_args()

    # Imported here so --help works without the heavy env.
    import torch  # noqa: F401
    import o_voxel
    from trellis2.pipelines import Trellis2ImageTo3DPipeline

    print(f"[t2] loading microsoft/TRELLIS.2-4B (first run downloads ~16 GB) ...", flush=True)
    pipeline = Trellis2ImageTo3DPipeline.from_pretrained("microsoft/TRELLIS.2-4B")
    pipeline.cuda()

    print(f"[t2] running: {args.input}  res={args.resolution} seed={args.seed}", flush=True)
    image = Image.open(args.input)
    mesh = pipeline.run(
        image,
        seed=args.seed,
        pipeline_type=args.resolution,
        preprocess_image=not args.no_preprocess,
    )[0]
    mesh.simplify(16777216)  # nvdiffrast 2^24 cap

    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    print(f"[t2] baking GLB: decimation={args.decimation_target} tex={args.texture_size} "
          f"remesh={not args.no_remesh}", flush=True)
    glb = o_voxel.postprocess.to_glb(
        vertices=mesh.vertices,
        faces=mesh.faces,
        attr_volume=mesh.attrs,
        coords=mesh.coords,
        attr_layout=mesh.layout,
        voxel_size=mesh.voxel_size,
        aabb=[[-0.5, -0.5, -0.5], [0.5, 0.5, 0.5]],
        decimation_target=args.decimation_target,
        texture_size=args.texture_size,
        remesh=not args.no_remesh,
        remesh_band=1,
        remesh_project=0,
        verbose=True,
    )
    glb.export(args.output, extension_webp=True)
    print(f"[t2] wrote {args.output}", flush=True)


if __name__ == "__main__":
    main()
