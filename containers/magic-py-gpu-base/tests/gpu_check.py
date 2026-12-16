"""GPU check for magic-py-gpu-base (tests/checks.sh, check gpu).

With a visible CUDA device: compile and run a CuPy ElementwiseKernel through NVRTC (in float16
and float32, so the CUDA headers from the conda environment are needed), run a PyTorch CUDA
matrix product and compare both with the CPU result, and print the device name.
With no visible device: `import cupy` and `import torch` must still succeed; print a NOTE.

Environment:
  MAGIC_EXPECT_GPU=1   fail instead of passing when no device is visible (set by the smoke
                       scripts when they give the container a GPU).
Exit status 0 on success.
"""

import os
import sys

import cupy
import numpy
import torch
from cupy import _environment as cupy_environment


def device_count():
    """Number of CUDA devices CuPy sees; 0 when there is no driver or no device."""
    try:
        return cupy.cuda.runtime.getDeviceCount()
    except cupy.cuda.runtime.CUDARuntimeError as err:
        print(f"no CUDA device: {err}")
        return 0


def main():
    expect_gpu = os.environ.get("MAGIC_EXPECT_GPU") == "1"
    print(f"CONDA_PREFIX={os.environ.get('CONDA_PREFIX')!r}")
    print(f"cupy {cupy.__version__}, CUDA runtime {cupy.cuda.runtime.runtimeGetVersion()}; "
          f"torch {torch.__version__}, built for CUDA {torch.version.cuda}")

    n = device_count()
    torch_sees = torch.cuda.is_available()
    if n == 0:
        if torch_sees:
            print("torch sees a CUDA device but CuPy does not")
            return 1
        if expect_gpu:
            print("a GPU was requested (MAGIC_EXPECT_GPU=1) but no device is visible")
            return 1
        print("NOTE: no CUDA device visible; cupy and torch import, GPU work skipped")
        return 0
    if not torch_sees:
        print("CuPy sees a CUDA device but torch.cuda.is_available() is False")
        return 1

    props = cupy.cuda.runtime.getDeviceProperties(0)
    name = props["name"].decode()
    cc = f"{props['major']}.{props['minor']}"
    driver = cupy.cuda.runtime.driverGetVersion()
    print(f"device 0: {name}, compute capability {cc}, driver CUDA version {driver}")
    print(f"CuPy CUDA path: {cupy_environment.get_cuda_path()}")

    # CuPy: a kernel compiled at run time by NVRTC.
    kernel = cupy.ElementwiseKernel(
        "T x, T y", "T z", "z = x * y + (T)1", "magic_gpu_probe")
    for dtype in (numpy.float16, numpy.float32):
        a = cupy.arange(8, dtype=dtype)
        got = kernel(a, a).get()
        want = numpy.arange(8, dtype=dtype) ** 2 + 1
        if not numpy.array_equal(got, want):
            print(f"CuPy kernel ({numpy.dtype(dtype).name}) returned {got}, expected {want}")
            return 1
    print("CuPy ElementwiseKernel (float16, float32): ok")

    # PyTorch: a CUDA tensor operation.
    gen = torch.Generator().manual_seed(7)
    x = torch.rand(64, 64, generator=gen, dtype=torch.float32)
    on_gpu = (x.to("cuda") @ x.to("cuda")).cpu()
    on_cpu = x @ x
    if not torch.allclose(on_gpu, on_cpu, rtol=1e-3, atol=1e-3):
        print("PyTorch CUDA matmul differs from the CPU result")
        return 1
    print(f"PyTorch CUDA matmul on {torch.cuda.get_device_name(0)}: ok")
    print(f"NOTE: {name} (compute capability {cc}): CuPy kernel and PyTorch CUDA matmul ran")
    return 0


if __name__ == "__main__":
    sys.exit(main())
