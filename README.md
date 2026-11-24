# mleff — standalone eFF (electron Force Field)

Standalone port of the **prokop/FireCore** eFF implementation. CPU: C++ (`eFF.h`/`eFF_lib.cpp`, ctypes via `pyBall`). GPU: OpenCL kernel `eFF.cl` via PyOpenCL.

This is intentionally **not** a Zverina-Hamiltonian port; selected Zverina API/tutorial features are included, but the physics and parameters are prokop/FireCore. See `PORTING.md` for the exact port manifest and `TESTING_STATUS.md` for what currently works.

## Build

```bash
cmake -S cpp -B cpp/Build                    # first-time configure; cpp/Build is gitignored
cmake --build cpp/Build --target eFF_lib -j4 # creates cpp/Build/libs/Molecular/libeFF_lib.so
# optimized build: cmake -S cpp -B cpp/Build -DRELEASE=ON   ASan: -DWITH_ASAN=ON
```

`tests/run.sh` is the preferred build entry point because it also refreshes test symlinks. The inherited `pyBall` import-time rebuild machinery assumes an already configured CMake build tree; configure once before relying on it. Disable import-time rebuilds with `CPP_RECOMPILE=0`.

## Layout

```
cpp/src/{eFF_lib.cpp, DynamicOpt.cpp}   # the only .cpp files
cpp/include/{math,molecular,dataStructures,base}/   # headers split topically (4 -I dirs)
cpp/libs/Molecular/CMakeLists.txt       # eFF_lib target
cpp/common_resources/                   # eFF params .dat, cl/eFF.cl, xyz/
pyBall/{eFF.py, eFF_terms.py, cpp_utils_.py, atomicUtils.py, elements.py, lammps_utils.py}
pyBall/OCL/{eFF_ocl.py, OpenCLBase.py, clUtils.py}
pyBall/GUI/{GLGUI.py, shaders/}         # OpenGL viewer infra (for tests/view/)
tests/{cpu,parity,examples,lammps,view}/   # topical tests; each leaf has data, common_resources symlinks
tests/inputs/                           # scan_data/, EMolecules/, molecules/, H2O_*.xyz fixtures
tests/out/                              # generated artifacts (gitignored)
data/                                   # .xyz/.fgo fixtures (was sketches_SDL/Molecular/data)
doc/                                    # audits, guides, parity workflow, derivations
```

## Test

```bash
tests/run.sh                                        # rebuild lib + refresh leaf symlinks
cd tests/cpu     && python3 test_erfx_refit.py      # CPU regression (CH4-bPaired, FD check)
cd tests/parity  && python3 test_ocl_vs_cpu.py      # CPU<->GPU force parity (expect ~1e-5)
cd tests/parity  && python3 run_relax_parity_protocol.py   # 3-stage CPU/GPU relax parity
cd tests/parity  && bash run_relaxed_scans_1d.sh    # 2000-step relax scans H2/CH4/H2O + parity PNGs
cd tests/examples && python3 run_process_xyz_e.py   # driver example (H2O_spins relax)
cd tests/examples && python3 tutorial_H2O_relax.py dimer   # H2O tutorial (mol2 -> H-bond)
cd tests/view     && python3 xyz_view_new.py -f ../out/relax_parity/gpu_long_trj.xyz   # transparent-electron viewer
```

Verified on RTX 3090: static force parity 1.6e-5; fixed-nuclei relax-scan energy parity up to ~2e-4. See `TESTING_STATUS.md` for the full matrix, caveats, and tests that are not currently runnable.

`data` and `common_resources` symlinks inside each `tests/` leaf are required (created by `tests/run.sh`).
Python deps: numpy, pyopencl (GPU), matplotlib, scipy. Optional: PyQt5/PyOpenGL for viewers, `lammps` Python module for LAMMPS drivers.

## Docs

- `PORTING.md` — exact provenance, what is ported/not ported, and where to look for future Zverina porting
- `TESTING_STATUS.md` — verified/partially-working/not-run test matrix and known defects
- `doc/zverina_reference/PHYSICS_DIFFS.md` — detailed upstream three-way physics comparison
- `doc/zverina_reference/PORT_eFF_optimization.md` — upstream Zverina-hybrid port notes and reference numbers
- `doc/workflows/eFF_OpenCL_batch.md` — why OpenCL: batched replicas (geometry maps, parameter sweeps, force feedback)
- `doc/eFF_PyTorch_design.md` — design doc for a differentiable PyTorch eFF (parameter fitting vs DFT)
- `doc/workflows/EFF-GPU-CPU_parity.md` — CPU↔GPU parity playbook
- `tests/examples/tutorial_eFF_H2O.md` — H2O relaxation tutorial (`tutorial_H2O_relax.py`, mol2 inputs in `tests/inputs/EMolecules/`); includes mleff-number notes
- `tests/AGENTS.md` — test layout + how to run each category
