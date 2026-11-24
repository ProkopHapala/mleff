## Skill: eff_parity_expert
**Goal:** Achieve and debug parity between C++ eFF (CPU, double) and PyOpenCL eFF (GPU, float32) for small molecules.

**Reference playbooks:** 
- General: `.windsurf/workflows/forcefiled-parity-general.md`
- Analogy: [.windsurf/workflows/UFF-MMFF-parity.md](cci:7://file:///home/prokop/git/FireCore/.windsurf/workflows/UFF-MMFF-parity.md:0:0-0:0)
- Current status/notes: [tests/tEFF/check_EFF_forces_cpu_vs_gpu.md](cci:7://file:///home/prokop/git/FireCore/tests/tEFF/check_EFF_forces_cpu_vs_gpu.md:0:0-0:0), [tests/tEFF/EFF_cpu_vs_gpu_discussion.md](cci:7://file:///home/prokop/git/FireCore/tests/tEFF/EFF_cpu_vs_gpu_discussion.md:0:0-0:0)

### 1) Scope & Targets
- CPU reference: [cpp/common/molecular/eFF.h](cci:7://file:///home/prokop/git/FireCore/cpp/common/molecular/eFF.h:0:0-0:0) + `cpp/libs/Molecular/eFF_lib.cpp` via `pyBall/eFF.py`
- GPU target: [cpp/common_resources/cl/eFF.cl](cci:7://file:///home/prokop/git/FireCore/cpp/common_resources/cl/eFF.cl:0:0-0:0) via [pyBall/OCL/eFF_ocl.py](cci:7://file:///home/prokop/git/FireCore/pyBall/OCL/eFF_ocl.py:0:0-0:0)
- Systems: tiny molecules (H2O, NH3, CH4, etc.) that fit in one workgroup (ntot ≤ 32–64).
- Precision reality: CPU double vs GPU float32 → expect small float noise; tight parity is per-component force/energy within float tolerance.

### 2) Prereqs & Run Discipline
- In mleff, run CPU scripts from `tests/cpu/` and parity scripts from `tests/parity/`; the historical upstream `tests/tEFF/` path no longer exists.
- Build/refresh symlinks first with `tests/run.sh`; scripts themselves arrange the repository root on `sys.path`, so no manual `PYTHONPATH` is normally needed.
- Use `python3 test_ocl_vs_cpu.py` from `tests/parity/` for the first static-force check.
- Ensure kernels are rebuilt when edited (`pyBall/OCL/eFF_ocl.py` loads `cpp/common_resources/cl/eFF.cl`).

### 3) Core Toggles (CPU)
- Interaction switches on `eFF`:
  - `bEvalKinetic`, `bEvalEE`, `bEvalCoulomb`, `bEvalPauli`
  - `bEvalAE`, `bEvalAECoulomb`, `bEvalAEPauli`
  - `bEvalAA`, `bEvalCoreCorect`
  - `bUseECPs`, `iECPmodel`, [setCoreMode('a'|'f'|'e')](cci:1://file:///home/prokop/git/FireCore/cpp/common/molecular/eFF.h:1134:0-1153:1)
- Mode:
  - `'a'` all-electron; `'f'` frozen core; `'e'` ECP (GPU lacks ECP).
- Pairing: always two particles; no “single merged pair” mode.

### 4) Core Controls (GPU)
- Kernel covers kinetic, EE Coulomb+Pauli, AE Coulomb+Pauli, AA Coulomb. No ECP path.
- Frozen-core behavior via ion params (Zcore_eff = aParams.s2, Pauli/Coulomb when sP>0); `bFrozenCore` arg currently unused inside kernel.
- Pairing: represented by colocated ± spins; loader interprets `e2` as two electrons.

### 5) Input Validation Checklist
1. Count and layout:
   - `sysinds`: (na, ne, i0p, i0a) per system.
   - `pos`: ions [0:na), electrons [na:na+ne), `w` = size.
   - `aparams`: ion params `{Z, R_eff, Zcore_eff, A, B, C, D, E}`.
   - `espins`: per-electron spin.
2. From XYZ (`processXYZ_e` style):
   - Comment line: `na,ne,core %i %i %c`.
   - Electron lines: `e2` ⇒ ±1; `e+`/`e-` ⇒ single spin; optional size.
   - Fixed markers: leading `.`.
3. Cross-check CPU vs GPU inputs:
   - Positions, sizes, spins identical.
   - Ion params match (no ECP on GPU; compare only fields used).
   - Force buffers zeroed before run.
4. Sanity print min/max of `pos`, `aparams`, `espins` on host before launch.

### 6) Component-Isolated Parity Steps
Run one component at a time; record max abs diff and min/max force to catch zeros.
Recommended sequence (CPU flags; GPU unchanged but you inspect only relevant outputs):
1. **Kinetic only:** CPU `bEvalKinetic=1`, others 0. Compare `fsize` terms (fw on GPU).
2. **EE Coulomb only:** `bEvalEE=1`, `bEvalCoulomb=1`, `bEvalPauli=0`. Single pair (2e) at fixed separation; verify fx, fy, fz, fsize.
3. **EE Pauli only:** `bEvalEE=1`, `bEvalCoulomb=0`, `bEvalPauli=1`; test same-spin vs opposite-spin cases.
4. **AE Coulomb only:** `bEvalAE=1`, `bEvalAECoulomb=1`, `bEvalAEPauli=0`; 1 ion + 1 electron.
5. **AE Pauli only:** `bEvalAE=1`, `bEvalAECoulomb=0`, `bEvalAEPauli=1`; requires core electron present (Zcore_eff >0 or explicit core mode).
6. **AA Coulomb:** `bEvalAA=1` (others off); 2 ions test.
7. **Full (non-ECP):** All relevant flags on; compare forces & energies.
8. **Frozen-core flavor:** `coreMode='f'`, ensure GPU ion params set Zcore_eff; note no ECP parity possible.

### 7) Running the Harness
- CPU vs GPU compare: `python3 test_ocl_vs_cpu.py --system H2O --steps 0 --mode full` (adapt; see script flags).
- For component runs: add flags to disable components in CPU; GPU kernel unchanged but you ignore components not present.
- Capture outputs: print min/max of force buffers; compute max abs diff per component.
- Keep tolerances realistic: float32 → use ~1e-5 for small forces, ~1e-4 for full system; document exact observed noise.

### 8) Debugging Protocol (apply scientific_debug_protocol)
1. **If diff ≠ 0:** First verify inputs (Section 5).
2. **Pairwise tracing:** Enable CPU/GPU printf for a single system/atom pair:
   - Restrict to tiny system (2–3 particles). GPU: gate by gid, CPU: verbosity>3 or temporary printf in EE/AE loops.
   - Compare `dR`, `si/sj`, `fr`, `fsi/fsj`, `E` for one interaction.
3. **Symmetry check:** GPU computes (i,j) per-thread; ensure no double-count/omitted reaction (known issue if only one-sided accumulation). If needed, switch to half-matrix loop with atomics or accumulate both sides in one thread when ntot ≤ WG.
4. **Size-force (fw) check:** Ensure CPU `fsize` maps to GPU `fw` (electron) and that ion size forces are not expected (ions have no size DOF).
5. **Core mode check:** If coreMode='e' (ECP) on CPU, skip parity vs GPU (unsupported).
6. **Precision drift:** If only small deltas remain, quantify max abs diff and relative diff; align tolerances in harness.
7. **Strict printf mirroring for diffs:**
   - Use identical printf format strings on CPU and GPU so `diff`/`grep` works (e.g., `EE(%d,%d) dR(%.6f,%.6f,%.6f) s(%.6f,%.6f) fr(%.6f) fsi(%.6f) fsj(%.6f)`).
   - Gate GPU prints by `gid`/system; gate CPU by `(verbosity>3)` and atom indices to avoid log spam.
   - Include inputs and outputs in one line: indices, spins, charges, sizes, dR, fr, fsi, fsj, E. Keep ordering identical across CPU/GPU.
   - For AE/AA, also print ion params used (Z, R_eff, Zcore_eff) to confirm parameter parity.

### 9) Known Pitfalls
- GPU kernel lacks ECP path; compare only non-ECP/frozen-core.
- `bFrozenCore` kernel arg currently unused; behavior driven by aParams.s2 (Zcore_eff) and Pauli/Coulomb branches.
- Newton’s 3rd law: GPU one-sided accumulation can miss reaction forces if not mirrored; confirm by summing total force = ~0 for isolated systems.
- Pauli spin handling: spin product sign matters; ensure espins match CPU init.
- Sizes: GPU enforces min size (clamped) similarly to CPU? Check `max(w, 0.001f)` line.
- Float vs double: expect tiny drifts; do not chase beyond float tolerance.
- Logs that don’t match format are useless: if CPU/GPU printf formats diverge, harmonize first, then diff. Missing fields (spin/charge/size) often hide the real mismatch.

### 10) Minimal Example Matrix (suggested fixtures)
- EE Coulomb: two electrons, r = 1.0 Å, sizes 0.5.
- EE Pauli: two same-spin electrons, r = 1.0 Å.
- AE Coulomb: 1 H (Z=1), 1 e at r = 1.0 Å.
- AE Pauli/Core: 1 O with core electrons, 1 valence e at r = 0.7 Å.
- AA: two H at r = 1.5 Å.
- Full molecules: H2O, NH3, CH4 from `data/` and `tests/inputs/` fixtures.

### 11) Checklist (before declaring parity)
- [ ] Inputs match: positions, sizes, spins, ion params, counts.
- [ ] Force buffers non-zero where expected (min/max sanity).
- [ ] Component-wise diffs within tolerance for EE, AE, AA, Kinetic.
- [ ] Full-system diffs within tolerance; total force sum close to zero for isolated systems.
- [ ] Logged max abs diff per component, per system; captured seeds/configs.
- [ ] Documented any unsupported features (ECP) skipped.

### 12) Prior Parity / Findings to Reuse
- CPU side is double; GPU float32 → set tolerances accordingly.
- Kernel previously had force accumulation bugs; verify current accumulation (action/reaction) with pairwise printf.
- Force buffer readback via `fout` is available; use it instead of recomputing.

### 13) Commands Snippet Library
- Run compare: `cd tests/parity && python3 test_ocl_vs_cpu.py` (see script arguments for supported selectors)
- Toggle CPU components (inside script or pre-run): set eFF flags via `pyBall/eFF.py` bindings.
- Inspect forces: extend script to print `np.max(np.abs(f_cpu - f_gpu))`, and min/max of each force buffer.

### 14) Exit Criteria
- Component-isolated parity achieved within float tolerance.
- Full-system parity (non-ECP) within float tolerance, documented.
- Open issues (e.g., ECP parity, Newton’s 3rd handling) noted with TODOs.
