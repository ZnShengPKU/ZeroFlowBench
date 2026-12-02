# Validation recorded on 2026-12-02

The source distribution was checked in an independent directory on x86-64
Linux, without using the original experiment's Python virtual environment,
result files, or vendor source directories.

Completed checks:

- Fresh Python 3.12 virtual environment installed from
  `requirements-controller.txt`, including hash verification.
- All 32 task Dockerfiles and local COPY/ADD inputs passed source checks.
- Fixed upstream source archives downloaded and passed their SHA256 checks.
  Running `prepare` again completed successfully without replacing sources.
- The core `flowbench:dev` image and `flowbench:toolathlon` image built.
- Official Claude Code 2.1.218 used a local mock endpoint to submit a flow in
  two model calls. The sealed flow then executed through real Humanize/DSH
  and `harbor run`; the original business verifier ran, with no infrastructure
  error. The mock reward is not a model score.
- GitHub source checks passed.

A complete fresh rebuild of every external task image is **not claimed** by
these checks. A full build was also started; browser dependency downloads and
the upstream images/Lean/SaaS assets are substantially larger than this repo.
See the README for those external requirements. Docker layer/image caches may
be reused when their referenced images already exist.
