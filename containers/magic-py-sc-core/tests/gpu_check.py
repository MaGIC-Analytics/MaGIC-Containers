"""GPU check for magic-py-sc-core (tests/checks.sh, check gpu, only with MAGIC_EXPECT_GPU=1).

Needs a visible CUDA device. Runs, each small and seeded (42):
  - the device count CuPy and PyTorch see with CUDA_VISIBLE_DEVICES=0 (in a fresh process),
    the device name, compute capability and PyTorch's architecture list;
  - a CuPy kernel compiled at run time (NVRTC, float16 and float32) and a PyTorch CUDA matrix
    product, each compared with the CPU result;
  - rapids-singlecell PCA and neighbours on a 2,000 x 500 synthetic matrix on the GPU;
  - a three-epoch scVI model on the GPU.
Exit status 0 on success; prints one summary line starting with "NOTE: ".
"""

import os
import subprocess
import sys
import time

COUNT_CODE = (
    "import cupy, torch; "
    "print(cupy.cuda.runtime.getDeviceCount(), torch.cuda.device_count())"
)


def main():
    env = dict(os.environ, CUDA_VISIBLE_DEVICES="0")
    out = subprocess.run([sys.executable, "-c", COUNT_CODE], env=env, capture_output=True, text=True)
    if out.returncode != 0:
        print("device count failed:", out.stderr[-500:])
        return 1
    n_cupy, n_torch = map(int, out.stdout.split()[-2:])
    print(f"CUDA_VISIBLE_DEVICES=0: CuPy sees {n_cupy}, PyTorch sees {n_torch} device(s)")
    if n_cupy != 1 or n_torch != 1:
        return 1

    import cupy
    import numpy as np
    import torch

    if not torch.cuda.is_available():
        print("a GPU was requested (MAGIC_EXPECT_GPU=1) but torch sees no CUDA device")
        return 1
    name = torch.cuda.get_device_name(0)
    cc = ".".join(map(str, torch.cuda.get_device_capability(0)))
    arch = torch.cuda.get_arch_list()
    print(f"device 0: {name}, compute capability {cc}; torch.cuda.get_arch_list(): {' '.join(arch)}")

    kernel = cupy.ElementwiseKernel("T x, T y", "T z", "z = x * y + (T)1", "magic_gpu_probe")
    for dtype in (np.float16, np.float32):
        a = cupy.arange(8, dtype=dtype)
        if not np.array_equal(kernel(a, a).get(), np.arange(8, dtype=dtype) ** 2 + 1):
            print(f"CuPy kernel ({np.dtype(dtype).name}) differs from the CPU result")
            return 1
    gen = torch.Generator().manual_seed(42)
    x = torch.rand(64, 64, generator=gen)
    if not torch.allclose((x.cuda() @ x.cuda()).cpu(), x @ x, rtol=1e-3, atol=1e-3):
        print("PyTorch CUDA matmul differs from the CPU result")
        return 1

    import anndata
    import rapids_singlecell as rsc

    rng = np.random.default_rng(42)
    counts = rng.poisson(1.0, (2000, 500)).astype(np.float32)
    ad = anndata.AnnData(counts)
    t = time.time()
    rsc.get.anndata_to_GPU(ad)
    rsc.pp.normalize_total(ad, target_sum=1e4)
    rsc.pp.log1p(ad)
    rsc.pp.pca(ad, n_comps=20, random_state=42)
    rsc.pp.neighbors(ad, n_neighbors=15, random_state=42)
    rsc.get.anndata_to_CPU(ad)
    t_rsc = time.time() - t
    if ad.obsm["X_pca"].shape != (2000, 20) or ad.obsp["connectivities"].nnz == 0:
        print("rapids-singlecell PCA/neighbours gave no result")
        return 1

    import scvi

    scvi.settings.seed = 42
    ad2 = anndata.AnnData(counts.copy())
    scvi.model.SCVI.setup_anndata(ad2)
    model = scvi.model.SCVI(ad2, n_latent=8)
    t = time.time()
    model.train(max_epochs=3, accelerator="gpu", devices=1, enable_progress_bar=False)
    t_scvi = time.time() - t
    latent = model.get_latent_representation()
    used = next(model.module.parameters()).device.type
    if latent.shape != (2000, 8) or used != "cuda" or len(model.history["elbo_train"]) != 3:
        print(f"scVI: latent {latent.shape}, device {used}, epochs {len(model.history['elbo_train'])}")
        return 1

    print(f"NOTE: {name} (compute capability {cc}); CUDA_VISIBLE_DEVICES=0: CuPy {n_cupy}, "
          f"PyTorch {n_torch} device; arch list {' '.join(arch)}; CuPy kernel and PyTorch matmul ok; "
          f"rapids-singlecell {rsc.__version__} PCA + neighbours on 2000 x 500 in {t_rsc:.1f}s; "
          f"scVI {scvi.__version__} 3 epochs on cuda in {t_scvi:.1f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
