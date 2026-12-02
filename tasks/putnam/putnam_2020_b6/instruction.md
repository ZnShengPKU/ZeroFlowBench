Prove the fixed Lean theorem(s) in /app/Problem.lean.

Source: https://github.com/trishullab/PutnamBench/blob/a635813f5edf297d928f9bd5ef8324a26bdde09c/lean4/src/putnam_2020_b6.lean

Lean toolchain: v4.33.1; Mathlib only. Submit /app/proofs.json, an array of Lean proof terms in source placeholder order. Use local `have` lemmas as needed. Each term replaces exactly one `sorry`; the platform retains all imports, definitions, theorem types and namespaces. No new axioms, sorry, native_decide, unsafe code, custom elaborators or command declarations are allowed. For local checks, use `lean /app/Check.lean`; the image sets LEAN_PATH to the frozen Mathlib modules. Public verification is available through Lean; final verification rebuilds in a fresh environment and audits transitive axioms.

```lean
import Mathlib

open Filter Topology Set

/--
Let $n$ be a positive integer. Prove that $\sum_{k=1}^n(-1)^{\lfloor k(\sqrt{2}-1) \rfloor} \geq 0$.
-/
theorem putnam_2020_b6
(n : ℕ)
(npos : n > 0)
: ∑ k ∈ Finset.Icc 1 n, ((-1) ^ Int.floor (k * (Real.sqrt 2 - 1)) : ℝ) ≥ 0 :=
sorry

```
