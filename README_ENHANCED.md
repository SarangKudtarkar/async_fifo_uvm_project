# Enhanced-only asynchronous FIFO verification

The enhancement is additive. It does not overwrite the original RTL,
interface, UVM package, top, `filelist.f`, README, or baseline runner.

## Run

From `~/uvm_projects`:

    bash enhance_only.sh

Then:

    cd async_fifo_uvm_project
    SEEDS="1 2 3 4 5" bash scripts/run_enhanced_regression.sh

Longer random phase:

    RANDOM_TRANSACTIONS=1000 SEEDS="10 20 30" bash scripts/run_enhanced_regression.sh

## Added files

- `tb/fifo_enhanced_pkg.sv`: enhanced UVM test, accepted-transfer scoreboard,
  reset queue flush, randomized traffic, and functional coverage.
- `tb/tb_enhanced_top.sv`: separate enhanced testbench top.
- `filelist_enhanced.f`: enhanced-only compile list.
- `scripts/run_enhanced_regression.sh`: multi-seed Xcelium runner.
- `logs/enhanced/`: per-seed simulation logs.
- `coverage/enhanced/`: per-seed Xcelium coverage databases and optional URG reports.

## Validation note

The script is matched to the supplied `create2.sh` structure, but has not
been run in your Cadence installation. Review the summary for zero
mismatches and zero remaining reference entries. The unchanged FIFO RTL
is still an example design, not CDC sign-off RTL.
