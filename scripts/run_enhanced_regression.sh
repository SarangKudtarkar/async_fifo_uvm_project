#!/usr/bin/env bash
set -Eeuo pipefail

# Run from async_fifo_uvm_project:
#   SEEDS="11 22 33" bash scripts/run_enhanced_regression.sh
# Optional:
#   RANDOM_TRANSACTIONS=1000 SEEDS="1 2 3" bash scripts/run_enhanced_regression.sh

command -v xrun >/dev/null 2>&1 || {
  echo "ERROR: xrun not found. Load the Cadence Xcelium environment."
  exit 1
}
[[ -f filelist_enhanced.f ]] || {
  echo "ERROR: filelist_enhanced.f missing. Run enhance_only.sh first."
  exit 1
}

SEEDS="${SEEDS:-1 2 3 4 5}"
RANDOM_TRANSACTIONS="${RANDOM_TRANSACTIONS:-500}"
mkdir -p logs/enhanced coverage/enhanced
overall_status=0

for seed in $SEEDS; do
  log="logs/enhanced/xrun_seed_${seed}.log"
  covdir="coverage/enhanced/cov_seed_${seed}"
  rm -rf "$covdir"
  mkdir -p "$covdir"

  echo
  echo "=================================================="
  echo "Enhanced FIFO regression: seed=$seed"
  echo "Random transactions per phase=$RANDOM_TRANSACTIONS"
  echo "=================================================="

  if xrun -64bit -uvm -coverage all -covoverwrite \
      -covtest "async_fifo_enhanced_seed_${seed}" \
      -covworkdir "$covdir" \
      -f filelist_enhanced.f -top tb_enhanced_top \
      -seed "$seed" \
      +UVM_TESTNAME=async_fifo_enhanced_test \
      +RANDOM_TRANSACTIONS="$RANDOM_TRANSACTIONS" \
      -l "$log"; then

    if ! grep -q "ENHANCED_TEST_DONE" "$log"; then
      echo "FAIL seed=$seed: completion marker missing"
      overall_status=1
    elif grep -Eq 'UVM_FATAL[[:space:]]*:[[:space:]]*[1-9]|UVM_ERROR[[:space:]]*:[[:space:]]*[1-9]' "$log"; then
      echo "FAIL seed=$seed: UVM errors/fatals detected"
      overall_status=1
    elif ! grep -Eq 'ENHANCED_SUMMARY.*Mismatches=0.*Remaining=0' "$log"; then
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
  echo "Enhanced regression: PASS"
else
  echo "Enhanced regression: FAIL (inspect logs/enhanced)"
fi
echo "Logs: logs/enhanced/"
echo "Coverage databases: coverage/enhanced/"
echo "=================================================="

if command -v urg >/dev/null 2>&1; then
  for covdir in coverage/enhanced/cov_seed_*; do
    [[ -d "$covdir" ]] || continue
    echo "Attempting URG report for $covdir"
    urg -dir "$covdir" -report "${covdir}/urg_report" || \
      echo "WARNING: URG report command failed for $covdir; retain the database for manual inspection."
  done
else
  echo "NOTE: urg not found; Xcelium coverage databases were retained without HTML reports."
fi

exit "$overall_status"
