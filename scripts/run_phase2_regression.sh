#!/usr/bin/env bash
set -Eeuo pipefail

command -v xrun >/dev/null 2>&1 || {
  echo "ERROR: xrun not found. Load the Cadence Xcelium environment."
  exit 1
}
[[ -f filelist_phase2.f ]] || {
  echo "ERROR: filelist_phase2.f missing. Run enhance_phase2.sh first."
  exit 1
}

SEEDS="${SEEDS:-1 2 3 4 5}"
mkdir -p logs/phase2 coverage/phase2
overall_status=0

for seed in $SEEDS; do
  log="logs/phase2/xrun_seed_${seed}.log"
  covdir="coverage/phase2/cov_seed_${seed}"
  rm -rf "$covdir"
  mkdir -p "$covdir"

  echo
  echo "=================================================="
  echo "Async FIFO Phase 2: seed=$seed"
  echo "=================================================="

  if xrun -64bit -uvm -coverage all -covoverwrite \
      -covtest "async_fifo_phase2_seed_${seed}" \
      -covworkdir "$covdir" \
      -f filelist_phase2.f -top tb_phase2_top \
      -seed "$seed" \
      +UVM_TESTNAME=async_fifo_phase2_test \
      -l "$log"; then

    if ! grep -q "PHASE2_TEST_DONE" "$log"; then
      echo "FAIL seed=$seed: completion marker missing"
      overall_status=1
    elif grep -Eq 'UVM_FATAL[[:space:]]*:[[:space:]]*[1-9]|UVM_ERROR[[:space:]]*:[[:space:]]*[1-9]' "$log"; then
      echo "FAIL seed=$seed: UVM errors/fatals detected"
      overall_status=1
    elif ! grep -Eq 'PHASE2_SUMMARY.*Mismatches=0.*Remaining=0' "$log"; then
      echo "FAIL seed=$seed: clean scoreboard summary missing"
      overall_status=1
    else
      echo "PASS seed=$seed"
    fi
  else
    echo "FAIL seed=$seed: xrun returned non-zero"
    overall_status=1
  fi
done

echo
echo "=================================================="
if [[ "$overall_status" -eq 0 ]]; then
  echo "Phase 2 regression: PASS"
else
  echo "Phase 2 regression: FAIL (inspect logs/phase2)"
fi
echo "Logs: logs/phase2/"
echo "Coverage databases: coverage/phase2/"
echo "=================================================="

if command -v urg >/dev/null 2>&1; then
  for covdir in coverage/phase2/cov_seed_*; do
    [[ -d "$covdir" ]] || continue
    urg -dir "$covdir" -report "${covdir}/urg_report" || \
      echo "WARNING: URG report failed for $covdir; coverage database retained."
  done
else
  echo "NOTE: urg not found; coverage databases retained."
fi

exit "$overall_status"
