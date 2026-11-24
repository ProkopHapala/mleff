# eFF Tests — topical layout

## Purpose

CPU vs GPU parity validation plus CPU-only tests and example drivers for the eFF
(electron force field). Semi-quantum force field using localized electron-pair
Gaussians.

## Layout

- `cpu/`      — CPU-only tests: `test_erfx_refit.py`, `run_tests.py`, `run_dynamics.py`,
                `run_evalPieces.py`, `run_scan_constr.py`, `run_scan_Oe_ECP.py`, `plot_EA/EE.py`,
                `run_fire_study.py` + `fire_study_lib.py`
- `parity/`   — CPU↔GPU (OpenCL) parity: `test_ocl_vs_cpu.py`, `debug_singlepoint_cpu_gpu.py`,
                `run_relax_parity_protocol.py` (short/long/scan stages),
                `eval_plot_cpu_gpu_maps.py`, `run_relaxed_scans_*.sh`, `plot_scan_parity.py`,
                `compare_*.py`, parity notes/guides
- `examples/` — drivers & tutorials: `tutorial_H2O_relax.py` + `tutorial_eFF_H2O.md`,
                `run_process_xyz{,_e,_1d}.py`
- `lammps/`   — LAMMPS drivers (need `lammps` python module): `run_eff_lammps*.py`,
                `run_lammps_2d_map.py`, `H2O_eff.lammps` + `.data`
- `view/`     — trajectory viewers: `xyz_view.py`, `xyz_view_new.py` (PyQt5+PyOpenGL;
                transparent-electron .xyz/.fgo viewer, `-f trajectory.xyz`)
- `inputs/`   — shared inputs: `scan_data/` (relaxed-scan xyz + `__spins_fc` variants),
                `EMolecules/` (.mol2 for `processMol2`), `molecules/` (fire_study inputs),
                `H2O_{spins,spins_fc,pairs,pairs_fc}.xyz` fixtures
- `out/`      — generated artifacts (gitignored): relax_parity dumps, scan plots, trajs;
                legacy output-like files excluded from `inputs/` during cleanup

## Local Contracts

- **Run from the leaf dir** — scripts use relative paths (`data/`, `../inputs/`, `../out/`).
  Each leaf has `data` and `common_resources` symlinks (created by `tests/run.sh`).
- **Build first**: `tests/run.sh` rebuilds `libeFF_lib.so` + refreshes symlinks.
- **Static-force parity:** check at `dt=0` first (should be ~1e-5). Relaxation parity is
  harder due to integrator/path differences (f64 CPU vs f32 GPU + GPU esize floor).
- **Relaxed scan protocol:** `run_relax_parity_protocol.py` uses fixed ions, `dt=0.01`,
  damping=0.1, 2000 steps; default in/out under `../inputs/scan_data`, `../out/relax_parity`.
- **mol2 inputs** (`processMol2`, `processMol2`-based tutorial): under `inputs/EMolecules/`.

## Verification

- `cd parity && python3 -u test_ocl_vs_cpu.py` — max force diff ~1e-5
- `cd cpu && python3 -u test_erfx_refit.py` — regression: |F|=9.9e-5, FD 2e-4
- `cd parity && ./run_relaxed_scans_1d.sh` — full 2000-step relax-scan parity
- `cd examples && python3 tutorial_H2O_relax.py dimer` — H-bond formation demo

## Child DOX Index

- No child subtrees
