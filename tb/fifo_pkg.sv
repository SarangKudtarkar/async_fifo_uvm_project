package fifo_pkg;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `uvm_analysis_imp_decl(_wr)
  `uvm_analysis_imp_decl(_rd)

  // ----------------------------------------------------------
  // Transaction
  // ----------------------------------------------------------

  class fifo_item extends uvm_sequence_item;

    rand bit wr_en;
    rand bit rd_en;
    rand bit [7:0] data;

    bit [7:0] observed_data;
    bit is_reset;

    `uvm_object_utils_begin(fifo_item)
      `uvm_field_int(wr_en, UVM_ALL_ON)
      `uvm_field_int(rd_en, UVM_ALL_ON)
      `uvm_field_int(data, UVM_ALL_ON)
      `uvm_field_int(observed_data, UVM_ALL_ON)
      `uvm_field_int(is_reset, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "fifo_item");
      super.new(name);
    endfunction

  endclass

  // ----------------------------------------------------------
  // Driver
  // ----------------------------------------------------------

  class fifo_driver extends uvm_driver #(fifo_item);

    `uvm_component_utils(fifo_driver)

    virtual fifo_if vif;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      if (!uvm_config_db#(virtual fifo_if)::get(
            this, "", "vif", vif))
        `uvm_fatal("NOVIF", "Driver virtual interface not configured")
    endfunction

    task drive_write(fifo_item tr);
      @(negedge vif.wr_clk);
      vif.wr_en = tr.wr_en;
      vif.wdata = tr.data;

      @(posedge vif.wr_clk);
      @(negedge vif.wr_clk);
      vif.wr_en = 0;
    endtask

    task drive_read(fifo_item tr);
      @(negedge vif.rd_clk);
      vif.rd_en = tr.rd_en;

      @(posedge vif.rd_clk);
      @(negedge vif.rd_clk);
      vif.rd_en = 0;
    endtask

    task run_phase(uvm_phase phase);
      fifo_item tr;

      vif.wr_en = 0;
      vif.rd_en = 0;
      vif.wdata = '0;

      forever begin
        seq_item_port.get_next_item(tr);

        fork
          drive_write(tr);
          drive_read(tr);
        join

        seq_item_port.item_done();
      end
    endtask

  endclass

  // ----------------------------------------------------------
  // Monitor
  // Separate write and read analysis ports
  // ----------------------------------------------------------

  class fifo_monitor extends uvm_component;

    `uvm_component_utils(fifo_monitor)

    virtual fifo_if vif;

    uvm_analysis_port #(fifo_item) wr_ap;
    uvm_analysis_port #(fifo_item) rd_ap;

    bit cov_wr;
    bit cov_rd;
    bit cov_full;
    bit cov_empty;

    covergroup fifo_cg;
      cp_wr: coverpoint cov_wr;
      cp_rd: coverpoint cov_rd;
      cp_full: coverpoint cov_full;
      cp_empty: coverpoint cov_empty;
      wr_rd_cross: cross cov_wr, cov_rd;
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);

      wr_ap = new("wr_ap", this);
      rd_ap = new("rd_ap", this);

      fifo_cg = new();
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      if (!uvm_config_db#(virtual fifo_if)::get(
            this, "", "vif", vif))
        `uvm_fatal("NOVIF", "Monitor virtual interface not configured")
    endfunction

    task run_phase(uvm_phase phase);

      fork

        begin : write_monitor
          fifo_item tr;

          forever begin
            @(posedge vif.wr_clk);

            if (vif.rst_n) begin
              cov_wr = vif.wr_en && !vif.full;
              cov_rd = vif.rd_en && !vif.empty;
              cov_full = vif.full;
              cov_empty = vif.empty;

              fifo_cg.sample();

              if (vif.wr_en && !vif.full) begin
                tr = fifo_item::type_id::create("wr_transaction");
                tr.wr_en = 1;
                tr.data = vif.wdata;
                tr.is_reset = 0;
                wr_ap.write(tr);
              end
            end
          end
        end

        begin : read_monitor
          fifo_item tr;

          forever begin
            @(posedge vif.rd_clk);

            if (vif.rst_n) begin
              cov_wr = vif.wr_en && !vif.full;
              cov_rd = vif.rd_en && !vif.empty;
              cov_full = vif.full;
              cov_empty = vif.empty;

              fifo_cg.sample();

              if (vif.rd_en && !vif.empty) begin
                tr = fifo_item::type_id::create("rd_transaction");
                tr.rd_en = 1;
                tr.observed_data = vif.rdata;
                tr.is_reset = 0;
                rd_ap.write(tr);
              end
            end
          end
        end

        begin : reset_monitor
          fifo_item tr;

          forever begin
            @(negedge vif.rst_n);

            tr = fifo_item::type_id::create("reset_transaction");
            tr.is_reset = 1;

            wr_ap.write(tr);
          end
        end

      join

    endtask

  endclass

  // ----------------------------------------------------------
  // Scoreboard
  // ----------------------------------------------------------

  class fifo_scoreboard extends uvm_component;

    `uvm_component_utils(fifo_scoreboard)

    uvm_analysis_imp_wr #(fifo_item, fifo_scoreboard) wr_imp;
    uvm_analysis_imp_rd #(fifo_item, fifo_scoreboard) rd_imp;

    bit [7:0] expected[$];

    int unsigned writes;
    int unsigned reads;
    int unsigned mismatches;

    function new(string name, uvm_component parent);
      super.new(name, parent);

      wr_imp = new("wr_imp", this);
      rd_imp = new("rd_imp", this);
    endfunction

    function void write_wr(fifo_item tr);

      if (tr.is_reset) begin
        expected.delete();
        `uvm_info("SCB", "Reference FIFO flushed on reset", UVM_MEDIUM)
      end
      else begin
        expected.push_back(tr.data);
        writes++;
      end

    endfunction

    function void write_rd(fifo_item tr);

      bit [7:0] exp;

      reads++;

      if (expected.size() == 0) begin
        mismatches++;
        `uvm_error("SCB", "Read observed with empty reference queue")
      end
      else begin
        exp = expected.pop_front();

        if (exp !== tr.observed_data) begin
          mismatches++;

          `uvm_error("SCB",
            $sformatf("Mismatch expected=%02h actual=%02h",
                      exp, tr.observed_data))
        end
      end

    endfunction

    function void report_phase(uvm_phase phase);
      super.report_phase(phase);

      `uvm_info("SCB",
        $sformatf("Writes=%0d Reads=%0d Mismatches=%0d Remaining=%0d",
                  writes, reads, mismatches, expected.size()),
        UVM_NONE)

      if (mismatches != 0)
        `uvm_error("SCB", "Scoreboard detected data errors")

      if (expected.size() != 0)
        `uvm_error("SCB", "Reference FIFO not empty at end of test")

    endfunction

  endclass

  // ----------------------------------------------------------
  // Agent
  // ----------------------------------------------------------

  class fifo_agent extends uvm_agent;

    `uvm_component_utils(fifo_agent)

    fifo_driver driver;
    fifo_monitor monitor;
    uvm_sequencer #(fifo_item) sequencer;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      driver = fifo_driver::type_id::create("driver", this);
      monitor = fifo_monitor::type_id::create("monitor", this);

      sequencer =
        uvm_sequencer#(fifo_item)::type_id::create("sequencer", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction

  endclass

  // ----------------------------------------------------------
  // Environment
  // ----------------------------------------------------------

  class fifo_env extends uvm_env;

    `uvm_component_utils(fifo_env)

    fifo_agent agent;
    fifo_scoreboard scoreboard;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      agent = fifo_agent::type_id::create("agent", this);

      scoreboard =
        fifo_scoreboard::type_id::create("scoreboard", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);

      agent.monitor.wr_ap.connect(scoreboard.wr_imp);
      agent.monitor.rd_ap.connect(scoreboard.rd_imp);
    endfunction

  endclass

  // ----------------------------------------------------------
  // Sequence
  // ----------------------------------------------------------

  class fifo_sequence extends uvm_sequence #(fifo_item);

    `uvm_object_utils(fifo_sequence)

    function new(string name = "fifo_sequence");
      super.new(name);
    endfunction

    task send(bit wr, bit rd, bit [7:0] data);

      fifo_item tr;

      tr = fifo_item::type_id::create("tr");

      start_item(tr);

      tr.wr_en = wr;
      tr.rd_en = rd;
      tr.data = data;

      finish_item(tr);

    endtask

    task body();

      // Fill FIFO.
      `uvm_info("SEQ", "Directed FIFO fill", UVM_MEDIUM)

      for (int i = 0; i < 16; i++)
        send(1, 0, 8'(i));

      // Overflow attempt.
      send(1, 0, 8'hEE);

      repeat (4)
        send(0, 0, 0);

      // Drain FIFO.
      `uvm_info("SEQ", "Directed FIFO drain", UVM_MEDIUM)

      for (int i = 0; i < 16; i++)
        send(0, 1, 0);

      // Underflow attempt.
      send(0, 1, 0);

      repeat (4)
        send(0, 0, 0);

      // Random traffic.
      `uvm_info("SEQ", "Randomized FIFO traffic", UVM_MEDIUM)

      repeat (250) begin

        fifo_item tr;

        tr = fifo_item::type_id::create("random_tr");

        start_item(tr);

        if (!tr.randomize())
          `uvm_fatal("RAND", "Randomization failed")

        finish_item(tr);

      end

      // Drain remaining data.
      repeat (32)
        send(0, 1, 0);

      repeat (8)
        send(0, 0, 0);

    endtask

  endclass

  // ----------------------------------------------------------
  // Test
  // ----------------------------------------------------------

  class async_fifo_test extends uvm_test;

    `uvm_component_utils(async_fifo_test)

    fifo_env env;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      env = fifo_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);

      fifo_sequence seq;

      phase.raise_objection(this);

      seq = fifo_sequence::type_id::create("seq");
      seq.start(env.agent.sequencer);

      repeat (10)
        @(posedge env.agent.monitor.vif.wr_clk);

      `uvm_info("TEST", "TEST_DONE", UVM_NONE)

      phase.drop_objection(this);

    endtask

  endclass

endpackage
