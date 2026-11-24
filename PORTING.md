# eFF porting scope, provenance, and non-ported upstream work

**Status date:** 2026-12-02
**Scope decision:** this repository is intentionally a standalone port of the **prokop/FireCore eFF implementation**, plus a small set of Zverina-branch API/driver features needed for the H2O `mol2` tutorial. It is **not** a port of the Zverina Hamiltonian or Zverina parameter set.

This file is the authoritative port manifest. Runtime/test status is in `TESTING_STATUS.md`.

---

## 1. Source trees and exact provenance

The port was made file-by-file; there is no git submodule or shared git history with either source repository.

| source | role in mleff | reference |
|---|---|---|
| `/home/prokop/git/FireCore`, branch `prokop` | primary physics, optimizer, OpenCL, ctypes/Python driver, tests, data | snapshot copied 2026-11-24; most files still match commit `85cf4f32cb8b3ff3c5c2cb017669edda9eae9e97` |
| `/home/prokop/git/FireCore-zverina`, branch `Zverina` | selected API features, `processMol2` tutorial inputs/docs, reference physics comparison | commit `dd6f4b6fb96b6a207b221cdb8a62ca8e8b553bdb` |

Two Zverina reference documents are copied verbatim into this repository because they are essential porting documentation:

- `doc/zverina_reference/PHYSICS_DIFFS.md` — detailed per-term comparison of original Zverina, prokop, and hybrid Zverina physics.
- `doc/zverina_reference/PORT_eFF_optimization.md` — notes from the opposite-direction port (prokop optimizer into the Zverina branch), including A/B numbers and caveats.

Those files describe the Zverina hybrid branch, **not** the physics in this repository. They are included as precise instructions for future porting work.

---

## 2. What is ported exactly

### 2.1 C++ core and optimizer

| mleff file | provenance / modification state |
|---|---|
| `cpp/src/DynamicOpt.cpp` | byte-identical to prokop/FireCore |
| `cpp/include/math/DynamicOpt.h` | byte-identical to prokop/FireCore |
| `cpp/include/math/Lingebra.h` and other math headers | byte-identical to prokop/FireCore |
| `cpp/include/molecular/InteractionsGauss.h` | byte-identical to prokop/FireCore; therefore uses prokop's Pauli terms and guarded denominator |
| `cpp/include/molecular/eFF.h` | prokop/FireCore plus only `copyAtomForces()`; no Zverina Hamiltonian terms |
| `cpp/include/molecular/MMFFBuilder.h` | prokop/FireCore pre-PN-refactor state plus the `nepair`/`npi` mol2 lone-pair fix described below |
| `cpp/include/molecular/eFF_LAMMPS.h`, `eFF_LAMMPS_funcs.h` | byte-identical to prokop/FireCore |
| all other headers under `cpp/include/{base,dataStructures,math,molecular}` | byte-identical to prokop/FireCore, except where explicitly noted above |
| `cpp/src/eFF_lib.cpp` | prokop/FireCore base plus selected Zverina additions listed in §3 |
| `cpp/common_resources/cl/eFF.cl` | byte-identical to prokop/FireCore OpenCL kernel |

The port contains 30 topical headers:

- `base/`: `constants.h`, `datatypes.h`, `globals.h`, `libUtils.h`, `macroUtils.h`, `testUtils.h`
- `dataStructures/`: `LimitedGraph.h`
- `math/`: `DynamicOpt.h`, `Forces.h`, `Lingebra.h`, `Mat3.h`, `Vec2.h`, `Vec3.h`, `Vec3Utils.h`, `VecN.h`, `fastmath.h`, `integerOps.h`, `physics_constants.h`, `quaternion.h`, `raytrace.h`
- `molecular/`: `Atoms.h`, `InteractionsGauss.h`, `Kekule.h`, `MMFFBuilder.h`, `MMFFBuilderBase.h`, `MMFFparams.h`, `eFF.h`, `eFF_LAMMPS.h`, `eFF_LAMMPS_funcs.h`, `molecular_utils.h`

### 2.2 Python and OpenCL host code

| mleff file | provenance / modification state |
|---|---|
| `pyBall/eFF.py` | prokop/FireCore base plus selected Zverina bindings/features and local import/ABI guards |
| `pyBall/eFF_terms.py` | byte-identical to prokop/FireCore |
| `pyBall/cpp_utils_.py` | byte-identical to prokop/FireCore |
| `pyBall/atomicUtils.py` | byte-identical to prokop/FireCore |
| `pyBall/elements.py` | byte-identical to prokop/FireCore |
| `pyBall/lammps_utils.py` | byte-identical to prokop/FireCore |
| `pyBall/OCL/eFF_ocl.py` | byte-identical to prokop/FireCore |
| `pyBall/OCL/OpenCLBase.py` | byte-identical to prokop/FireCore |
| `pyBall/OCL/clUtils.py` | byte-identical to prokop/FireCore |
| `pyBall/GUI/GLGUI.py` and shaders | copied from prokop/FireCore for `tests/view/xyz_view*.py` |
| `pyBall/OCL/__init__.py`, `pyBall/GUI/__init__.py` | new package markers needed for standalone imports |

### 2.3 Data and test inputs

Committed inputs are part of the source tree and are not treated as regenerable artifacts:

- `data/` — 99 small `.xyz`/`.fgo` fixtures copied from `FireCore/cpp/sketches_SDL/Molecular/data/`; the upstream self-referential `data` symlink was deliberately not copied. Three explicit relaxed-output files (`eff_relaxed.xyz`, `H2_eFF_relaxed.fgo`, `H2O_relaxed.fgo`) were excluded from inputs and kept only as ignored local artifacts under `tests/out/legacy_data_outputs/`.
- `cpp/common_resources/` — force-field/element `.dat` files, `xyz/CH4.xyz`, and the canonical OpenCL kernel path required by `eFF_ocl.py`.
- `tests/inputs/H2O_{spins,spins_fc,pairs,pairs_fc}.xyz` — small CPU/GPU parity fixtures.
- `tests/inputs/scan_data/` — 9 small scan-input files regenerated during the port:
  - atom-only `distscan_H2.xyz`, `distscan_CH4.xyz`, `distscan_H2O.xyz`, `angdistscan_H2O.xyz`
  - electron-augmented `distscan_H2__spins_fc.xyz`, `distscan_CH4__spins_fc.xyz`, `distscan_H2O__spins_fc.xyz`, `angdistscan_H2O__spins_fc.xyz`
  - upstream `distscan_Oe.xyz`
- `tests/inputs/EMolecules/` — 22 tutorial/example `.mol2` and `.xyz` inputs. Eleven upstream files with output-like or regenerable names (`*_relaxed.xyz`, `*_rand.xyz`, `Progress().xyz`, `WrongDoubleH2O.xyz`) were excluded from the input tree and kept only as ignored local artifacts under `tests/out/legacy_emolecules_outputs/`.
- `tests/inputs/molecules/` — 24 small molecule `.xyz` inputs copied from `FireCore-zverina/export/molecules/`; verified byte-identical when copied.
- `tests/lammps/H2O_eff.lammps`, `H2O_eff_lammps.data` — LAMMPS example inputs.

Generated outputs under `tests/out/`, `tests/examples/artifacts/`, scan trajectories, plots, `.npy` arrays, and relaxed-output `.xyz`/`.fgo` files are intentionally not source inputs and are gitignored.

### 2.4 Tests and documentation

All Python/shell/markdown test files present in `FireCore/tests/tEFF` at the port snapshot are represented in the topical `tests/` tree, except `ToDo_EFF.guide.md`, which was moved to `doc/ToDo_EFF.guide.md` rather than deleted. Paths inside the scripts were patched for the standalone layout.

Ported documentation includes:

- `doc/topical_audit/eFF_optimizer_speedup.md`
- `doc/topical_audit/eFF_CPU_review_2026-11-08.md`
- `doc/Markdown/eFF_documentation.md`
- `doc/workflows/EFF-GPU-CPU_parity.md`
- `doc/workflows/eFF_OpenCL_batch.md`
- `tests/parity/EFF_cpu_vs_gpu_tutorial.guide.md`
- `tests/parity/check_EFF_forces_cpu_vs_gpu.md`
- `tests/examples/tutorial_eFF_H2O.md`

---

## 3. Selected Zverina features that are ported

These are API/driver/features only. They do **not** import Zverina's Hamiltonian.

1. **`processMol2()`** in `cpp/src/eFF_lib.cpp` and `pyBall/eFF.py`
   Source: `FireCore-zverina/cpp/libs/Molecular/eFF_lib.cpp`, around line 993; Python wrapper around line 855.
   Loads `.mol2` through `MMFFBuilder`, auto-generates electron pairs, optionally relaxes, and copies energies/positions/forces.

2. **`setFixedAtoms()` / `bFixedAtoms`**
   Source: Zverina `eFF_lib.cpp` around line 972.
   In mleff it currently affects the `processMol2` path. It is not the full Zverina `processXYZ_e` integration.

3. **NULL-safe `run(..., bool* bConv)` ABI**
   The prokop `run()` implementation was kept, but a convergence output pointer compatible with Zverina callers was added. The Python wrapper passes a real pointer rather than relying on undefined variadic ctypes behavior.

4. **`copyAtomForces()` in `eFF.h`**
   Small output helper needed by `processMol2`; this is the only physics-header addition relative to prokop/FireCore `eFF.h`.

5. **`MMFFBuilder::load_mol2` lone-pair fix**
   `nepair` and `npi` from `AtomTypes.dat` are now passed into `insertAtom`. Without this, oxygen configurations did not generate lone pairs. This fix is intentionally retained even though it changes upstream prokop behavior.

6. **`processXYZ` EOF last-configuration fix**
   The final configuration is processed at EOF. This is a correctness fix also present in the Zverina hybrid work.

7. **H2O tutorial chain**
   `tests/examples/tutorial_H2O_relax.py`, `tests/examples/tutorial_eFF_H2O.md`, and `tests/inputs/EMolecules/` were ported so the `processMol2` workflow can be reproduced.

8. **Python convenience/API pieces**
   `processMol2` sizing dry run, `relax_auto`, `setFixedAtoms`, `EFF_LIB` library selection, and guards for optimizer/debug symbols not present in alternative libraries.

---

## 4. What is deliberately not ported from Zverina physics

The canonical detailed reference is `doc/zverina_reference/PHYSICS_DIFFS.md`. The short exact checklist is:

| Zverina/origZ feature | state in mleff | where to port from |
|---|---|---|
| different-spin Pauli term with `rho2` and singular `(S22-1)` denominator | **not ported**; mleff uses prokop's finite `(S22+1)` form | `FireCore-zverina/cpp/common/molecular/InteractionsGauss.h`; `PHYSICS_DIFFS.md` §1a |
| unguarded same-spin `(S22²-1)` pole behavior | **not ported**; mleff keeps prokop's `1e-12` guard | same file; `PHYSICS_DIFFS.md` §1b |
| `addPauliMultiGauss` and multi-Gaussian core Pauli path | **not ported** | `InteractionsGauss.h`, `eFF.h`; `PHYSICS_DIFFS.md` §1c, §2d |
| Tomas's point-nucleus electron attraction | **not ported**; mleff uses prokop's core-width-smearing convention | `eFF.h` `evalAE`; `PHYSICS_DIFFS.md` §2a |
| explicit 4-term core-cloud atom–atom repulsion | **not ported**; mleff uses prokop's screened point-charge `evalAA` | `eFF.h` `evalAA`; `PHYSICS_DIFFS.md` §2b |
| `evalAE_MultiGauss` / coreMode `'m'` | **not ported** | `eFF.h`; `PHYSICS_DIFFS.md` §2d |
| `paramsSi`, `eConst`, mutable `rho2` parameter machinery | **not ported** | `eFF.h` and exports listed in §5 |
| Zverina defaults C `R_eff=0.179`, N `0.2`, O `0.1` | **not ported**; mleff has C `0.621427`, N `0.1`, O `0.167813` | `default_AtomParams2` in `eFF.h`; `PHYSICS_DIFFS.md` §2g |
| Zverina `min_esize=0.0` | **not ported**; mleff uses `0.1` | same section |
| mutable `KRSrho` member and setter | **not ported**; mleff uses fixed `constexpr` values | same section |
| Zverina XYZ header `na,ne,core` and spin encoded by `e+/e-/e2` names | **not ported**; mleff keeps prokop XYZ/FGO conventions | `eFF.h` IO functions; `PHYSICS_DIFFS.md` §2h |

Consequently, absolute energies in mleff are prokop/FireCore-basin energies, not Zverina-basin energies. Example: the H2O tutorial converges around **−346 eV/H2O** in mleff, whereas Zverina-reference numbers are typically around **−450 eV/H2O** for the corresponding tutorial systems. This is expected and is not a regression.

---

## 5. Zverina exports and Python APIs not ported

The following functions exist in `FireCore-zverina/cpp/libs/Molecular/eFF_lib.cpp` but have no mleff export:

| missing C++ export | Zverina source location | purpose / consumer |
|---|---:|---|
| `setKRSrho` | line ~955 | runtime scan of Pauli `KRSrho` |
| `setGaussPauliSizes` | line ~960 | set multi-Gaussian core sizes |
| `setEnergyConstant` | line ~968 | set multi-Gaussian energy scale |
| `setParsECandPS` | line ~977 | combined `eConst` + Gaussian-size parameter setter |
| `TemporarySetOneParameter` | line ~989 | placeholder/ad-hoc parameter hook |
| `EvalTwoElectrons` | line ~1065 | two-electron Coulomb/Pauli plotting driver |
| `EvalHE` | line ~1108 | hydrogen-electron term plotting driver |
| `EvalH2` | line ~1139 | H2 rho2 scan driver |
| `FindMinrho2` | line ~1210 | scan minimum as function of `rho2` |

Corresponding Python wrappers are in `FireCore-zverina/pyBall/eFF.py`: `setKRSrho` (~474), `setPauliGaussSizes` (~481), `setEnergyConstant` (~495), `setParsECandPS` (~507), `EvalTwoElectrons` (~794), `EvalHE` (~802), `FindMinrho2` (~812), `EvalH2` (~903).

### `processXYZ_e` is only partially aligned

mleff has prokop's narrower `processXYZ_e` ABI. Zverina's version additionally has:

- `fapos` atom-force output,
- `convSum` convergence counter,
- fixed-atom handling inside `processXYZ_e`,
- different default `optAlg` behavior,
- coupling to the Zverina XYZ/core-mode parser.

To port it, compare:

- Zverina C++: `FireCore-zverina/cpp/libs/Molecular/eFF_lib.cpp`, `processXYZ_e` around line 880
- Zverina Python: `FireCore-zverina/pyBall/eFF.py`, `processXYZ_e` around line 445
- mleff C++: `cpp/src/eFF_lib.cpp`
- mleff Python: `pyBall/eFF.py`

---

## 6. Zverina test/analysis scripts not ported

These files exist in `FireCore-zverina/tests/tEFF` but are absent from mleff. Most depend on the missing Zverina exports above, so copying the scripts without the physics/API would not make them runnable.

- `AI_angdist_show.py`
- `AI_angdist_show_MGP.py`
- `AI_angdist_sim.py`
- `AI_angdist_sim_MGP.py`
- `AI_angdist_sim_MGP_H2O.py`
- `Single_relax.py`
- `ToDo_EFF.md`
- `minimum.py`
- `plotHE.py`
- `plotSample.py`
- `plotSampleExample.py`
- `plotSampleSize.py`
- `plot_CH3.py`
- `plot_H2.py`
- `plot_NH3.py`
- `plot_rho2.py`
- `plot_two_electrons.py`
- `run_energyToBondlength.py`

The Zverina `export/scan_data/` directory also contains additional scan inputs not copied here, including the larger CH4 angular/distance scan files and several single/double-H2O scan variants. They were not copied because their consuming scripts are not ported and they are regenerable scan datasets. If porting those scripts, inspect:

`FireCore-zverina/tests/tEFF/export/scan_data/`

---

## 7. FireCore/prokop work not ported or intentionally omitted

The port targets the library, OpenCL host, tests, LAMMPS example inputs, and lightweight viewers. The following upstream FireCore items are intentionally outside scope:

- SDL application `cpp/apps/EFF/EFFapp.cpp` and sketch binaries.
- SDL test programs `cpp/sketches_SDL/Molecular/test_eFF*.cpp`.
- `cpp/common/OpenCL/OCL_EFF.h` — unused C++ OpenCL host wrapper.
- experimental kernels `eFF_new.cl`, `eFF_new_better.cl`, `eFF_Opus.cl`.
- legacy headers `eFF_old.h`, `eFF_old_aPar.h`, `eFF_bak.h`, `eFF_plots.h`.
- unrelated reactive force-field files `FlexibleAtomReactiveFF*.h`, `ReactiveFF.cpp`.
- CLCFGO viewer chain (separate AO-integrals dependency chain).
- generated upstream `export/` outputs.

Important newer upstream divergence: `MMFFBuilder.h` in prokop/FireCore has since gained PN/epair export machinery (for example commit `0323233c`, “implemented epairs wave1”). That newer machinery is **not** in mleff. The mleff file is the pre-PN-refactor prokop state plus only the mol2 `nepair`/`npi` fix. If updating `MMFFBuilder.h`, do not blindly overwrite it; first preserve the lone-pair fix, then review the PN-related upstream diff.

---

## 8. Recommended procedure if Zverina physics/API parity is ever desired

1. **Decide the target Hamiltonian first.** Do not mix terms accidentally. The hybrid described in `PHYSICS_DIFFS.md` is: Tomas's Hamiltonian + selected prokop correctness fixes + prokop optimizer. That is different from both current mleff and original Zverina.
2. **Start with `InteractionsGauss.h`.** Port/reconcile the different-spin `rho2` term, same-spin denominator policy, and `addPauliMultiGauss`. Use `PHYSICS_DIFFS.md` §1 as the checklist.
3. **Then port `eFF.h` assembly differences.** `evalAE`, `evalAA`, `evalAE_MultiGauss`, `paramsSi/eConst`, defaults, `min_esize`, mutable `KRSrho`, and XYZ/FGO format behavior. Use §2 of the same document.
4. **Port exports in one ABI patch.** Add the missing functions listed in §5 and extend `processXYZ_e` consistently in C++ and ctypes together.
5. **Only then copy Zverina analysis scripts.** They depend on the missing exports and often assume Zverina XYZ semantics.
6. **Add reference-energy tests before accepting the port.** Current mleff tests validate internal consistency of the prokop Hamiltonian. They cannot detect a wrong Zverina port because they do not encode Zverina reference energies.
7. **Keep A/B libraries if refitting matters.** `PORT_eFF_optimization.md` explains why Zverina parameter fits may change when correctness fixes such as paired-electron self-Coulomb are introduced.

---

## 9. Artifact policy for this repository

Commit:

- source code,
- build scripts,
- documentation,
- small input fixtures and parameter files,
- test inputs needed to reproduce tests.

Do not commit:

- trajectories or relaxed outputs produced by test runs,
- scan output `.xyz` trajectories,
- `.npy` arrays, plots, bitmaps, logs,
- `cpp/Build/`, Python `__pycache__/`, `.vscode/`,
- anything under `tests/out/` or `tests/examples/artifacts/`.

Large artifacts are easy to regenerate and must remain in gitignored artifact/output directories.
