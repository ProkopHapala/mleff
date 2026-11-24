# eFF in PyTorch — Design Document

Status: design only, no code yet. Companion to `doc/workflows/eFF_OpenCL_batch.md` (which describes *why* we batch replicas) and `PORTING.md` §5 (what the OCL path cannot do).

## 1. Motivation

The OpenCL path gives throughput — thousands of replicas relaxed per launch — but **no derivatives with respect to physics parameters**. The fitting loop we actually want:

```
θ  = { Pauli KRSrho, per-element atom params {Z,R_eff,Zcore_eff,PA..PE}, kinetic prefactor }
E*(θ), F_a*(θ) = relax electrons → total energy and atom forces at the relaxed electronic state
L(θ) = Σ_configs [ wE (E* − E_dft)² + wF |F_a* − F_a^dft|² + wG |x* − x_dft|² ]
θ ← θ − η · ∂L/∂θ          (Adam / L-BFGS)
```

needs `∂/∂θ` through the whole pipeline: energy eval → electron relaxation → forces. PyTorch provides exactly that: autograd through analytic pair terms, GPU batching, mature optimizers, and cheap Hessian-vector products for implicit differentiation. It is a natural successor to the OCL path for the *fitting* role; OCL stays the high-throughput *evaluation/screening* engine.

Bonus: `torch.erf` is native and exact → the `erfx_e6` minimax approximant is unnecessary in torch (keep it as an optional "bit-parity mode" when matching the C++ library).

## 2. What is differentiable

| quantity | role | differentiable? |
|---|---|---|
| atom positions `x_a`, electron positions `x_e` | state | yes (gives `F_a`, `F_e`) |
| electron sizes `s_e` | state (relax DOF) | yes — keep positive via `s = exp(σ)` or softplus parameterization |
| `KRSrho` (Pauli) | fit target θ | yes |
| `aparams` per element `{Z, R_eff, Zcore_eff, PA..PE}` | fit target θ | yes (per-element parameter table, gathered per atom) |
| electron spin `σ = ±1` | discrete input | **no** — fixed input, not fitted |
| `e2` merged-orbital representation | bookkeeping | drop it — adopt the GPU convention of explicit `e+/e-` spins (simpler and naturally differentiable) |

Energy terms to port verbatim from `cpp/src/eFF_lib.cpp` / `cpp/include/InteractionsGauss.h` (+ `eFF.cl` cross-check): kinetic `T_i`, e–e Coulomb + Pauli (`getPauliGauss_New` incl. `qq`-scaled opposite-spin term), a–e Coulomb + Pauli + ECP corrections (`PA..PE`), a–a Coulomb. All are analytic Gaussian pair terms — each is ~tens of lines of tensor ops.

## 3. The differentiation-through-relaxation problem (the interesting part)

The loss is evaluated at the **relaxed electronic state** `x_e*(θ)`. Two regimes:

### a) Energy loss — exact and cheap (envelope theorem)

`L = E(x_a, x_e*(θ); θ)`. At the relaxed state `∂E/∂x_e = 0`, so the total derivative collapses:

```
dL/dθ = ∂E/∂θ |_{x_e*}        — single-level backprop, EXACT
```

The relaxation itself can run **detached** (no graph through the trajectory); only the final eval needs autograd. Zero memory overhead.

### b) Atom-force loss — needs the implicit term

`F_a* = −∂E/∂x_a|_{x_e*}`. Its parameter derivative:

```
dF_a*/dθ = ∂F_a/∂θ + (∂F_a/∂x_e) · dx_e*/dθ ,
dx_e*/dθ = −H_ee⁻¹ · ∂F_e/∂θ        (implicit function theorem)
```

`H_ee` is the electronic Hessian — size `4·ne × 4·ne` (positions+sizes). For `ne ≤ ~30` that is ≤120×120 → we can **materialize H directly** (double autograd / `torch.func.hessian`) and `torch.linalg.solve` — no CG needed. Cost: one Hessian build per loss eval, trivial at our system sizes.

Options ranked:
1. **IFT with dense solve** — exact, cheap, recommended.
2. **Truncated unrolling** — backprop through last K relax steps (retain graph). Simple, biased, memory O(K·ne). Good cross-check.
3. **Detached heuristic** — ignore the `dx_e*/dθ` term (`∂F_a/∂θ` only). Free, biased; acceptable as warm start / ablation.

### c) Alternative formulation — fit forces directly

Penalize `|F_a|` at DFT-relaxed geometries (target = 0) plus `|F_a − F_a^dft|` on distorted geometries. Same IFT machinery as (b).

## 4. Data layout

Mirror the two OCL use cases:

- **Padded batch** `[B, n_tot_max, 4]` + masks — for UC2 (same topology replicated with different params) and same-molecule geometry maps. All-pairs via broadcasted `[B,n,n]` ops — trivial for `n ≤ 64`. **Start here.**
- **Flat segments** `[Σn_i]` + prebuilt pair-index tensors + `index_add_` force assembly — for heterogeneous datasets (many distinct DFT geometries/species). Same memory layout philosophy as the OCL flat buffers.

`n_tot ≤ ~64` → ≤2048 pairs/system → all-pairs is always affordable; no neighbor lists needed.

## 5. Proposed module layout

```
pyBall/torch_eFF.py         # differentiable eval_energy() → (Etot, Ekin, Eee, Epauli, Eae, Eaa), batched
pyBall/torch_eFF_relax.py   # batched damped-MD + FIRE on electrons/sizes (fixable atoms), returns x_e*
pyBall/torch_eFF_fit.py     # loss assembly + IFT force-gradient, param-table nn.Parameters
tests/torch/                      # parity tests vs libeFF_lib.so, toy fitting demos
```

Parameter table as `nn.Parameter` on a per-element `[n_el, 8]` tensor (init from `ATOM_PARAMS`); atoms gather their row. Keep params in physical range via clamped transforms (e.g. `R_eff = softplus(r)`), not hard clamps that kill gradients.

Relaxation: port the `localMD` damped-MD stepper 1:1 first (it is the parity reference), add vectorized FIRE next (`fire_state` per replica is already how `fit_density_fire` works in OCL).

## 6. Validation plan (parity-first)

- **P0 eval parity**: same `.xyz` inputs through `libeFF_lib.so` and torch → `|ΔE| < 1e-6` (float64), `|ΔF| < 1e-5`. Test on `data/*.xyz` + regenerated `tests/inputs/scan_data/*__spins_fc.xyz`. Both exact-`erf` and `erfx_e6`-approximant modes.
- **P1 relax parity**: fixed-atom electron relaxation on scan inputs → `E*` and `x_e*` parity vs CPU/OCL (see `run_relaxed_scans_1d.sh` results: OCL-CPU already ~2e-4).
- **P2 autodiff sanity**: `∂E/∂θ` vs central finite differences; envelope-theorem identity check (energy-loss gradient must equal the unrolled one to ~1e-8); IFT force-gradient vs FD on a small perturbation.
- **P3 toy fit**: perturb a param (e.g. `R_eff` of O, or `KRSrho`), generate synthetic targets with the C++ lib, fit back → must recover the original value. Self-consistency before real DFT data.
- **P4 real fit**: DFT reference set (needs generation — out of scope for P0–P3), dataset batching, `torch.compile`, f32/f64 study.

## 7. Risks / open questions

- **Pauli term near `S→1`** (coincident same-spin pairs): the `1/(1−S²)`-type denominators need a soft clamp — hard clamps produce zero/wrong gradients. Check `getPauliGauss_New` saturation path.
- **float64 vs float32**: force-quality fitting probably wants f64; consumer GPUs (RTX 3090) run f64 at ~1/64 rate — but our tensors are tiny, so f64-on-GPU is still fine; CPU torch is a viable fallback.
- **ECP terms** (`PA..PE`, `bUseECPs`): the OCL kernel lacks them, CPU has them → torch can actually *surpass* the GPU coverage and fit ECP params too.
- **Discrete spins**: spin assignment is combinatorial — fit only continuous DOF; keep spin as input.
- **`e2` orbitals**: GPU/torch use explicit ± spins; fine, but note CPU `e2` includes an internal Coulomb term the pair representation already captures — verify in P0.
- **DFT reference data** does not exist in-repo yet — P3 sidesteps it with synthetic targets.

## 8. Recommendation

**Yes — implement it.** The eFF energy function is ~200 lines of analytic pair terms; a torch port is small and the payoff is exactly the missing piece of the OCL path: analytic `∂(E*, F_a*)/∂θ` via envelope theorem + a tiny dense-Hessian IFT solve. Suggested order: **P0 → P1 → P2** (parity and gradient machinery), then **P3 toy recovery fit** before touching real DFT data. Padded-batch layout first — UC2 parameter sweeps are the primary use case.
