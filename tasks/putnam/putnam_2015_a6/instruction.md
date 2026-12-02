Prove the fixed Lean theorem(s) in /app/Problem.lean.

Source: https://github.com/trishullab/PutnamBench/blob/a635813f5edf297d928f9bd5ef8324a26bdde09c/lean4/src/putnam_2015_a6.lean

Lean toolchain: v4.33.1; Mathlib only. Submit /app/proofs.json, an array of Lean proof terms in source placeholder order. Use local `have` lemmas as needed. Each term replaces exactly one `sorry`; the platform retains all imports, definitions, theorem types and namespaces. No new axioms, sorry, native_decide, unsafe code, custom elaborators or command declarations are allowed. For local checks, use `lean /app/Check.lean`; the image sets LEAN_PATH to the frozen Mathlib modules. Public verification is available through Lean; final verification rebuilds in a fresh environment and audits transitive axioms.

```lean
import Mathlib

/--
Let $n$ be a positive integer. Suppose that $A$, $B$, and $M$ are $n \times n$ matrices with real entries such that $AM = MB$, and such that $A$ and $B$ have the same characteristic polynomial. Prove that $\det(A-MX)=\det(B-XM)$ for every $n \times n$ matrix $X$ with real entries.
-/
theorem putnam_2015_a6
(n : ℕ)
(A B M : Matrix (Fin n) (Fin n) ℝ)
(npos : n > 0)
(hmul : A * M = M * B)
(hpoly : Matrix.charpoly A = Matrix.charpoly B)
: ∀ X : Matrix (Fin n) (Fin n) ℝ, (A - M * X).det = (B - X * M).det :=
sorry

```
