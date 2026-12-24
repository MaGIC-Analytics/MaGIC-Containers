"""GPU check for magic-py-cellbender (tests/checks.sh, check gpu, only with MAGIC_EXPECT_GPU=1).

Needs a visible CUDA device: prints the device, its compute capability and the driver's CUDA
version, runs a PyTorch CUDA matrix product and compares it with the CPU result. Exit status 0
on success, 1 when no device is visible or the results differ.
"""

import sys

import torch


def main():
    print(f"torch {torch.__version__}, built for CUDA {torch.version.cuda}")
    if not torch.cuda.is_available():
        print("a GPU was requested (MAGIC_EXPECT_GPU=1) but torch sees no CUDA device")
        return 1
    n = torch.cuda.device_count()
    name = torch.cuda.get_device_name(0)
    cc = ".".join(map(str, torch.cuda.get_device_capability(0)))
    arch = torch.cuda.get_arch_list()
    print(f"{n} device(s); device 0: {name}, compute capability {cc}; kernels for {' '.join(arch)}")
    gen = torch.Generator().manual_seed(7)
    x = torch.rand(64, 64, generator=gen, dtype=torch.float32)
    on_gpu = (x.to("cuda") @ x.to("cuda")).cpu()
    if not torch.allclose(on_gpu, x @ x, rtol=1e-3, atol=1e-3):
        print("PyTorch CUDA matmul differs from the CPU result")
        return 1
    print(f"NOTE: {name} (compute capability {cc}, {n} device(s)): PyTorch CUDA matmul ran")
    return 0


if __name__ == "__main__":
    sys.exit(main())
