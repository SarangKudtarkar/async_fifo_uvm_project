# Asynchronous FIFO UVM Project

## Project structure

- rtl/async_fifo.sv
- tb/fifo_if.sv
- tb/fifo_pkg.sv
- tb/tb_top.sv
- scripts/run_xrun_regression.sh
- logs/
- coverage/
- filelist.f

## Run a single simulation

Load your Cadence Xcelium environment, then run:

    xrun -64bit -uvm -f filelist.f -top tb_top +UVM_TESTNAME=async_fifo_test

## Run multiple seeds

    SEEDS="1 2 3 4 5" bash scripts/run_xrun_regression.sh

## Included test scenarios

- Directed FIFO fill
- Overflow attempt
- Directed FIFO drain
- Underflow attempt
- Randomized write/read traffic
- Independent write and read clocks
- Startup reset
- Separate read/write monitor analysis ports
- Reference queue scoreboard
- Gray pointer assertions
- Functional coverage sampling

## Important

This is a verification example, not a sign-off-ready CDC implementation.

The FIFO read latency, reset protocol, memory inference and scoreboard
sampling must be checked against the actual DUT specification.

The covergroup is sampled in simulation. Enable an Xcelium coverage
database using the options supported by your installed release if an
external coverage database and report are required.
