Prove the fixed Lean theorem(s) in /app/Problem.lean.

Source: https://github.com/openai/math/blob/7ef5c0cc5ca4b0e072b7a050fca09ab24bc6fa3a/lean/ComparatorChallenges/ShortEgyptianFractions.lean

Lean toolchain: v4.34.1; Mathlib only. Submit /app/proofs.json, an array of Lean proof terms in source placeholder order. Use local `have` lemmas as needed. Each term replaces exactly one `sorry`; the platform retains all imports, definitions, theorem types and namespaces. No new axioms, sorry, native_decide, unsafe code, custom elaborators or command declarations are allowed. For local checks, use `lean /app/Check.lean`; the image sets LEAN_PATH to the frozen Mathlib modules. Public verification is available through Lean; final verification rebuilds in a fresh environment and audits transitive axioms.

```lean
import Mathlib

namespace OAI

namespace ShortEgyptian

def IsExpansion (a b : ℕ) (ns : List ℕ) : Prop :=
  ns.Pairwise (· < ·) ∧ (∀ n ∈ ns, 2 ≤ n) ∧
    (ns.map (fun n => (1 : ℚ) / (n : ℚ))).sum = (a : ℚ) / (b : ℚ)

noncomputable def minLength (a b : ℕ) : ℕ :=
  sInf {k : ℕ | ∃ ns : List ℕ, IsExpansion a b ns ∧ ns.length = k}

noncomputable def maxMinLength (b : ℕ) : ℕ :=
  (Finset.Ico 1 b).sup (fun a => minLength a b)

theorem main :
    (∀ a b : ℕ, 1 ≤ a → a < b → ∃ ns : List ℕ, IsExpansion a b ns) ∧
    ∃ c₁ c₂ : ℝ, 0 < c₁ ∧ 0 < c₂ ∧ ∃ b₀ : ℕ, 2 ≤ b₀ ∧
      ∀ b : ℕ, b₀ ≤ b →
        c₁ * Real.log (Real.log (b : ℝ)) ≤ (maxMinLength b : ℝ) ∧
        (maxMinLength b : ℝ) ≤ c₂ * Real.log (Real.log (b : ℝ)) := by
  sorry

end ShortEgyptian

end OAI

```
