"""GPU check for magic-py-sc-downstream (tests/checks.sh, check gpu, only with MAGIC_EXPECT_GPU=1).

This image has no RAPIDS; its GPU stack is the base's CuPy and PyTorch. Needs a visible CUDA
device. Prints the device count CuPy and PyTorch see with CUDA_VISIBLE_DEVICES=0 (in a fresh
process), the device, its compute capability and PyTorch's architecture list; compiles and runs
a CuPy kernel through NVRTC (float16 and float32) and runs a PyTorch CUDA matrix product, each
compared with the CPU result. Exit status 0 on success; one summary line starting with "NOTE: ".
"""

import os
import subprocess
import sys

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
    print(f"NOTE: {name} (compute capability {cc}); CUDA_VISIBLE_DEVICES=0: CuPy {n_cupy}, "
          f"PyTorch {n_torch} device; arch list {' '.join(arch)}; CuPy kernel and PyTorch matmul ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
