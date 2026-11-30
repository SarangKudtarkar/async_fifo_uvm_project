#!/usr/bin/env bash
set -Eeuo pipefail

# Run from async_fifo_uvm_project:
# SEEDS="1 2 3" bash scripts/run_xrun_regression.sh

if ! command -v xrun >/dev/null 2>&1; then
  echo "ERROR: xrun not found in PATH."
  echo "Load the Cadence Xcelium environment first."
  exit 1
fi

if [[ ! -f filelist.f ]]; then
  echo "ERROR: filelist.f not found."
  echo "Run this script from async_fifo_uvm_project."
  exit 1
fi

SEEDS="${SEEDS:-1 2 3}"

mkdir -p logs coverage

overall_status=0

for seed in $SEEDS; do

  log="logs/xrun_seed_${seed}.log"

  echo
  echo "========================================"
  echo "Running FIFO test with seed $seed"
  echo "========================================"

  if xrun -64bit -uvm \
      -f filelist.f \
      -top tb_top \
      -seed "$seed" \
      +UVM_TESTNAME=async_fifo_test \
      -l "$log"; then

    if grep -Eq "UVM_FATAL[[:space:]]*:[[:space:]]*[1-9]|UVM_ERROR[[:space:]]*:[[:space:]]*[1-9]" "$log"; then
      echo "FAIL: UVM errors detected for seed $seed"
      overall_status=1

    elif grep -q "TEST_DONE" "$log"; then
      echo "PASS: seed $seed"

    else
      echo "FAIL: TEST_DONE marker not found for seed $seed"
      overall_status=1
    fi

  else
    echo "FAIL: xrun failed for seed $seed"
    overall_status=1
  fi

done

echo
echo "========================================"

if [[ "$overall_status" -eq 0 ]]; then
  echo "Regression completed without detected UVM errors."
else
  echo "Regression FAILED. Inspect logs."
fi

echo "========================================"

exit "$overall_status"
