#!/bin/bash
bash /tests/upstream-test.sh
status=$?
if [ -f /logs/verifier/reward.json ]; then mv /logs/verifier/reward.json /logs/verifier/original-reward-details.json; fi
exit "$status"
