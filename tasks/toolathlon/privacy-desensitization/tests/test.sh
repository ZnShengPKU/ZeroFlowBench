#!/bin/sh
set -u
mkdir -p /logs/verifier /tmp/flowbench-gt
cp -R /tests/groundtruth/. /tmp/flowbench-gt/
cd /tests
PYTHONPATH=/tests python -m evaluation.main --agent_workspace /app --groundtruth_workspace /tmp/flowbench-gt > /logs/verifier/native.log 2>&1
code=$?
if [ "$code" -eq 0 ]; then echo 1; else echo 0; fi > /logs/verifier/reward.txt
cat /logs/verifier/native.log
