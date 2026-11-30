# Async FIFO UVM Phase 2

This is additive. It does not overwrite the existing RTL, interface, enhanced
package/top, baseline filelists, or existing regression scripts.

## Install

Run from the directory containing `async_fifo_uvm_project`:

    bash enhance_phase2.sh

## Run

    cd async_fifo_uvm_project
    SEEDS="1 2 3 4 5" bash scripts/run_phase2_regression.sh

## Added files

- `tb/fifo_phase2_pkg.sv`: independent write/read drivers and sequencers,
  one-stream event monitor, serialized reference scoreboard, directed and
  randomized sequences, reset stress, data patterns and functional coverage.
- `tb/tb_phase2_top.sv`: separate Phase 2 top and blocked-operation assertions.
- `filelist_phase2.f`: Phase 2 compile list.
- `scripts/run_phase2_regression.sh`: multi-seed Xcelium runner.
- `logs/phase2/`: per-seed logs.
- `coverage/phase2/`: per-seed coverage databases.

## Important validation notes

This script is generated from the RTL and interface supplied with the request,
but has not been compiled or simulated in the user's Xcelium installation.
Run one seed first, inspect the complete log, then run the multi-seed regression.

The scoreboard serializes incoming events through one analysis FIFO. For
simultaneous accepted read/write events, FIFO ordering is preserved because
the read consumes the old head and the write appends at the tail. Reset flushes
the reference queue.

The supplied RTL's `rdata` is combinational (`mem[rbin]`), so the monitor
samples it at the active read clock edge before nonblocking pointer updates.

The data/occupancy coverage numbers are reported, not forced to an arbitrary
pass threshold. Coverage closure requires reviewing the generated reports and
checking that each meaningful bin has been hit.

The supplied RTL has Gray-pointer assertions already. The Phase 2 top adds
checks that blocked full/empty requests do not advance the respective pointer.
This is not a substitute for a structural CDC analysis or RTL sign-off.
