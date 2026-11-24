# mleff testing status — what works and what does not

**Status date:** 2026-12-02
**Hardware/software basis of the numerical results:** RTX 3090 OpenCL device, Linux, Python 3, current working tree before the final cleanup commit.

This file separates three things that are easy to confuse:

1. **verified working** — the command was run in mleff and produced the stated result,
2. **partially working / known defect** — the command starts or computes useful output but has a documented failure mode,
3. **not verified here** — missing dependency, interactive-only use, or too expensive for the validation pass.

The physics validated here is the **prokop/FireCore Hamiltonian**. These tests do not validate Zverina physics parity; see `PORTING.md`.

---

## 1. Build

| command | status | notes |
|---|---|---|
| `cmake -S cpp -B cpp/Build` | works | correct fresh-clone configure command |
| `cmake --build cpp/Build --target eFF_lib -j4` | works | produces `cpp/Build/libs/Molecular/libeFF_lib.so` |
| `tests/run.sh` | works | configures/builds as needed and refreshes per-leaf `data`/`common_resources` symlinks |

Caveat: importing `pyBall.eFF` invokes the inherited `cpp_utils_.py` rebuild machinery. That machinery assumes an already configured CMake build tree. For a fresh clone, run the CMake configure/build or `tests/run.sh` first rather than relying on import-time auto-rebuild.

---

## 2. Verified working tests

### 2.1 CPU correctness/regression

| test | result | representative output |
|---|---|---|
| `cd tests/cpu && python3 test_erfx_refit.py` | **PASS** | CH4-bPaired relaxation reaches `|F|min = 9.86e-5`; finite-difference force error `1.98e-4`; coincident-pair check `4.4e-6` |
| `cd tests/cpu && python3 run_tests.py` | **PASS** | passes after fixing stale upstream assumptions about `run()` return values |
| `cd tests/cpu && python3 run_evalPieces.py` | **PASS** | stale `outE=` keyword removed during port |
| `cd tests/cpu && python3 run_dynamics.py` | runs | 100-step ballistic MD on `H2O_shoot.fgo` completes |
| `cd tests/cpu && python3 run_scan_constr.py` | runs | H2 constrained/relaxed distance scan completes, 27 points |
| `cd tests/cpu && python3 run_scan_Oe_ECP.py` | runs | full/`ecp_q8`/`ecp_q6` Oe scan completes |
| `cd tests/cpu && python3 plot_EA.py` / `plot_EE.py` | run | plotting scripts execute |

Interpretation: the CPU library, ctypes bindings, FIRE optimizer interface, and the refit `erfx_e6` implementation are self-consistent. The finite-difference error is at the expected few-`1e-4` level for the current Gaussian/erf approximant mismatch, not machine precision.

### 2.2 CPU↔GPU/OpenCL parity

| test | result | representative output |
|---|---|---|
| `cd tests/parity && python3 test_ocl_vs_cpu.py` | **PASS** | max CPU/GPU force difference `1.60e-5` |
| `cd tests/parity && python3 debug_singlepoint_cpu_gpu.py` | **PASS** | total-energy difference about `9e-5`; Eee/Eae component shift is bookkeeping for CPU e2 orbitals vs GPU ±spin orbitals and cancels in `Etot` |
| `cd tests/parity && python3 eval_plot_cpu_gpu_maps.py` | **PASS** | 35-configuration angular/distance map; GPU−CPU RMS difference `1.1e-4`, max `2.3e-4` |
| `cd tests/parity && bash run_relaxed_scans_1d.sh` | **PASS** | fixed-nuclei 2000-step relax scans: H2 `Etot` difference `1.8e-5`, CH4 `1.4e-4`, H2O `2.0e-4`; parity PNGs written under `tests/out/` |

These are good parity results for single-precision GPU vs double-precision CPU execution. They validate the OpenCL port against the current CPU implementation; they do not validate either one against Zverina reference energies.

### 2.3 Production-driver examples

| test | result | notes |
|---|---|---|
| `cd tests/examples && python3 run_process_xyz_e.py` | runs | explicit-electron H2O input is relaxed/processed |
| `cd tests/examples && python3 run_process_xyz.py` | runs | 35-configuration angular/distance scan completes and produces `map2d_eFF.png` in the output area |
| direct `processMol2` check | passes functionally | output arrays finite; atom positions/forces/electron positions returned; with fixed atoms enabled, measured atomic displacement after relaxation was exactly `0.0` |

### 2.4 H2O tutorial / `processMol2` chain

`cd tests/examples && python3 tutorial_H2O_relax.py <cmd>` was run for all five commands:

| command | status | representative result |
|---|---|---|
| `dimer` | **PASS** | converged in 2883 iterations; `E=-692.539 eV`; `O...O=2.504 Å`; donor-H...acceptor distance `1.512 Å`; lone-pair/H-bond cosine `+0.98` |
| `dimer_bad` | **PASS** | reproduces the intended bad-contact/trap demonstration |
| `forces` | **PASS** | force-component demonstration runs |
| `water15` | **PASS** | 15-water example relaxes and finds 38 H-bonds by the script's distance criterion |
| `dtscan` | **PASS** | dt scan runs; in mleff the dt values converge to the same prokop/FireCore basin rather than showing the Zverina jitter-floor behavior |

Important interpretation: mleff energies are around **−346 eV/H2O**, not the roughly **−450 eV/H2O** Zverina-tutorial basin. That is expected because mleff uses prokop/FireCore parameters and Hamiltonian terms. See `PORTING.md` §4.

---

## 3. Partially working / known defects

### 3.1 Long relaxation trajectories diverge between CPU and GPU

`run_relax_parity_protocol.py` completes if `tests/out/relax_parity` is clean, and its short stage is tight. However, long and perturbed trajectories diverge in path.

This is not automatically a correctness failure: the CPU is double precision, the OpenCL kernel is mostly single precision, and the kernel has a different electron-size floor. Chaotic/stiff relaxation paths amplify those differences. Use static forces, energy maps, and fixed-length scan energies as strict parity criteria; use long trajectories only as qualitative checks.

### 3.2 Heap corruption in process/teardown paths

Observed failure modes inherited from upstream:

- `run_process_xyz_1d.py` computes all configurations and then terminates with `free(): invalid size` or a similar teardown error.
- `processMol2`-based large runs can complete the numerics and then crash with `free(): invalid next size` / `double free or corruption` during teardown. The Zverina port notes report the same class of failure in both original and hybrid libraries, so this is not introduced by mleff.

Practical impact: output written before teardown is often usable, but the process exit status is unreliable. This needs a dedicated memory-debugging session with ASan/Valgrind; do not hide it with Python-level exception handling.

### 3.3 Import-time rebuild machinery is fragile on a fresh clone

`cpp_utils_.py` historically expects a configured CMake build tree and then invokes `make` inside it. The fresh-clone path is now documented and `tests/run.sh` handles it, but direct `import pyBall.eFF` before configuring the build can still fail. Preferred workflow:

```bash
tests/run.sh
# or explicitly:
cmake -S cpp -B cpp/Build
cmake --build cpp/Build --target eFF_lib -j4
```

### 3.4 Alternative-library selection is only a mechanism, not a shipped comparison library

`EFF_LIB` and `CPP_BUILD_PATH` selection now work at the ctypes-binding level, and optimizer/debug symbols are guarded so libraries missing prokop-only exports can be imported. However, mleff does not build or ship `libeFF_lib_origZ.so`; that library exists only in the external Zverina porting tree. Thus A/B Zverina comparison is not available out of the box.

---

## 4. Not verified or not runnable in this validation pass

| item | status | reason |
|---|---|---|
| `tests/lammps/run_eff_lammps*.py` | not run | Python `lammps` module is not installed |
| `tests/lammps/run_lammps_2d_map.py` | not run | same missing dependency |
| `tests/cpu/run_fire_study.py` | not run | multi-stage sweep driver; expected runtime is hours |
| `tests/parity/run_relaxed_scans_2d.sh` | not run | expensive batch protocol; current scan-data coverage includes `*__spins_fc.xyz` inputs but no `*__pairs_fc.xyz` inputs |
| `tests/parity/batch_eval_plot_cpu_gpu_maps.sh` | not separately run | batch wrapper around the already verified map workflow |
| `tests/parity/compare_components.py`, `compare_eff_energies.py` | not standalone tests | log/component comparison helpers |
| `tests/view/xyz_view.py`, `xyz_view_new.py` | not interactively verified | PyQt5/PyOpenGL GUI viewer; requires a display/session interaction |

---

## 5. Known upstream numerical/implementation issues carried into mleff

These were documented in the FireCore audit and remain open. They are listed here so users do not mistake them for regressions introduced by the standalone restructure.

1. **Electron-size floor mismatch:** the GPU harness/kernel clamps very small electron sizes differently from the CPU (`min_esize=0.1` on CPU). This contributes to long-trajectory divergence.
2. **`evalKinetic` mutates electron sizes:** sizes below the floor are written back during evaluation rather than handled purely as a constraint in the integrator.
3. **Stale constraints:** `set_constrains`/`nfix` state can survive some reload/process paths.
4. **`processXYZ_e` mixed-size configurations:** buffers are sized from the first configuration, so mixed-size multi-configuration files can overflow or be mishandled.
5. **Optimizer final-evaluation edge case:** if the step budget is exhausted immediately after a move, `run()` can return without a final force/energy evaluation.
6. **Force-vs-energy approximant mismatch:** the Gaussian force approximation (`gauss_p8`-style derivative) and energy approximation (`erfx_e6`) are not exactly consistent, giving a residual few-`1e-4` finite-difference discrepancy.
7. **ECP caveats:** possible `rc=0` division edge case, length-unit assumptions not independently validated, and older `evalECP` code paths partly superseded/dead.
8. **FGO format contract incomplete:** occupancy/size/spin round-trip behavior is not fully specified or tested.
9. **Memory corruption in process/builder teardown:** see §3.2. This is the most important stability defect to fix next.

---

## 6. Recommended minimal regression suite

For a quick validation after changing code, run synchronously from the repository root:

```bash
tests/run.sh
cd tests/cpu     && python3 -u test_erfx_refit.py
cd ../../tests/parity  && python3 -u test_ocl_vs_cpu.py
cd ../../tests/examples && python3 -u tutorial_H2O_relax.py dimer
```

For a more complete parity pass:

```bash
cd tests/parity && python3 -u debug_singlepoint_cpu_gpu.py
python3 -u eval_plot_cpu_gpu_maps.py
bash run_relaxed_scans_1d.sh
```

Generated files go under `tests/out/` or `tests/examples/artifacts/` and are intentionally gitignored.
