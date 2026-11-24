# eFF on GPU — Why OpenCL: Batched Replica Evaluation

## The point of OpenCL

eFF is a cheap surrogate for DFT. Its GPU value is NOT speeding up one molecule (the C++ CPU path is already fast for a single system) — it is evaluating / relaxing **hundreds to thousands of independent system replicas in a single kernel launch**.

Design: **one replica = one OpenCL workgroup** (`nloc` threads, default 32, compile-time `MAX_LOC_SIZE`). Launch grid is `global_size = nsys * nloc`; each workgroup loads its whole system into `__local` memory and iterates internally — no host round-trips during relaxation.

Flat, gather-oriented buffers (no per-system objects):

| buffer      | type   | shape     | content |
|-------------|--------|-----------|---------|
| `sysinds`   | int4   | [nsys]    | `{na, ne, i0p, i0a}` per-system offsets |
| `pos`       | float4 | [ntot]    | ions then electrons `{x,y,z,s}` (s = Gaussian width) |
| `vel`       | float4 | [ntot]    | velocities incl. `dw/dt` (size velocity) |
| `force`     | float4 | [ntot]    | last-step forces |
| `aparams`   | float8 | [ntot_a]  | per-atom `{Z, R_eff, Zcore_eff, PA..PE}` |
| `espins`    | int8   | [ntot]    | +1/-1 per electron |
| `coreMap`   | int8   | [ntot]    | electron→host-ion map (frozen cores) |
| `fixmask`   | uint8  | [ntot]    | per-particle freeze flag |
| `Es`        | float8 | [nsys]    | `{Etot, ...components}` per replica |

Integrator inside `localMD`: damped MD `v ← damping·v + F·dt ; x ← x + v·dt` (positions AND sizes).

## Canonical use cases

### UC1 — Relax a whole geometry map in one launch

Each pixel of a parameter map = one geometry (e.g. a 2D water map: O–H distance × H–O–H angle; or one nucleus scanned on a grid). Stack all geometries into a single multi-geometry `.xyz` (records with `na,ne,core` header + `e+/e-`/`e2` electrons — see `tests/inputs/scan_data/angdistscan_H2O__spins_fc.xyz`, 35 systems). Fix the ions via `fixmask`, then:

```python
cl = EFF_OpenCL()
cl.load_xyzs('tests/inputs/scan_data/angdistscan_H2O__spins_fc.xyz')
for sys in cl.systems:
    sys['fixmask'] = [1]*sys['na'] + [0]*sys['ne']     # relax electrons (+sizes) only
cl.realloc_buffers(); cl.upload_data()
cl.relax_systems(n_steps=2000, dt=0.1, damping=0.5)    # ONE launch relaxes all replicas
cl.download_results()
# cl.Es_h[:,0] -> relaxed Etot per pixel; cl.force_h / cl.pos_h -> relaxed electron geometry
```

This is exactly what `run_relaxed_scans_*.py` / `eval_plot_cpu_gpu_maps.py` already do — CPU/GPU energy-map parity is ~1e-4 RMS over 35 systems.

### UC2 — Parameter sweeps / random search vs a reference

Same molecule, different physics per replica — for fitting eFF parameters against DFT (or experimental) energies and geometries:

- **Nuclear pseudopotential params** — `aparams` is already **per-atom, per-replica** (float8 `{Z, R_eff, Zcore_eff, PA..PE}`). After `upload_data()`, overwrite `aparams_h` per replica and re-upload → different core charges / Pauli-correction params / ECP-ish terms per system in ONE launch. Supports both grid sweeps and random (Monte-Carlo) sampling.

```python
for i, sys in enumerate(cl.systems):
    i0a = cl.sysinds_h[i,3]
    for j,(name,_) in enumerate(sys['ions']):
        cl.aparams_h[i0a+j,:] = sample_params(name)    # e.g. perturbed R_eff, Zcore_eff, PA..PE
cl.toGPU_(cl.aparams_buff, cl.aparams_h)
```

- **Pauli `KRSrho`** — currently a *global* kernel argument (same for all replicas in a launch). A rho/K/S sweep needs either one launch per parameter point, or a small kernel extension reading `KRSrho` per-system from a buffer (`Es`-like `[nsys]` float4). **TODO if sweeps over Pauli params are needed.**
- Spin configurations, `core_mode`, `fixmask` — already per-system.

After relaxing electrons (and optionally ions), compare each replica's final `Etot`, relaxed geometry and atom forces against the DFT reference → that residual is the loss for parameter optimization.

### UC3 — Atom-force check = the fitting feedback signal

The key observable: put the system at a **DFT-relaxed geometry**, relax **only the electrons** (`fixmask` on ions), then read `F_atoms`. If eFF is correctly parametrized, `F_atoms ≈ 0` at the DFT minimum and matches DFT forces elsewhere. The atom-force residual is the analogue of an ML backprop signal — it points parameters toward an eFF energy landscape whose minimum coincides with DFT's.

On OpenCL this feedback is **numerical** (run the kernel, read forces — no derivatives of forces w.r.t. parameters). Getting `∂F_atoms/∂θ` analytically is what motivates the PyTorch port — see `doc/eFF_PyTorch_design.md`.

## Constraints / known gaps (see PORTING.md §5)

- `na + ne ≤ nloc` (default 32) per system — larger systems are skipped with a warning. Fine for small-molecule fitting.
- float32 throughout → static parity vs CPU ~1e-5; long free-atom trajectories drift (esize-floor harmonization is an open item).
- No ECP path in kernel; `bFrozenCore` arg currently unused (frozen core is expressed via `aparams`/`coreMap` instead).
- `localMD` uses damped MD, not FIRE. FIRE exists only in `fit_density_fire` (density-fitting kernels `eval_density_grid` + `fire_step` — already batched, reusable for ρ(x)-matching workflows).
- `KRSrho` global per launch (see UC2).
