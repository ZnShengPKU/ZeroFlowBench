# Built by scripts/prepare_lean.py, with a frozen Mathlib and Lean toolchain.
FROM flowbench-lean:v4.34.1
WORKDIR /app
COPY Problem.lean /app/Problem.lean
ENV LEAN_PATH=/opt/lean-project/.lake/build/lib/lean:/opt/lean-project/.lake/packages/LeanSearchClient/.lake/build/lib/lean:/opt/lean-project/.lake/packages/Qq/.lake/build/lib/lean:/opt/lean-project/.lake/packages/aesop/.lake/build/lib/lean:/opt/lean-project/.lake/packages/batteries/.lake/build/lib/lean:/opt/lean-project/.lake/packages/importGraph/.lake/build/lib/lean:/opt/lean-project/.lake/packages/plausible/.lake/build/lib/lean:/opt/lean-project/.lake/packages/proofwidgets/.lake/build/lib/lean
