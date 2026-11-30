package fifo_enhanced_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `uvm_analysis_imp_decl(_enh_wr)
  `uvm_analysis_imp_decl(_enh_rd)

  class fifo_enh_item extends uvm_sequence_item;
    rand bit wr_en;
    rand bit rd_en;
    rand bit [7:0] data;
    bit [7:0] observed_data;
    bit is_reset;

    `uvm_object_utils_begin(fifo_enh_item)
      `uvm_field_int(wr_en, UVM_ALL_ON)
      `uvm_field_int(rd_en, UVM_ALL_ON)
      `uvm_field_int(data, UVM_ALL_ON)
      `uvm_field_int(observed_data, UVM_ALL_ON)
      `uvm_field_int(is_reset, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "fifo_enh_item");
      super.new(name);
    endfunction
  endclass

  class fifo_enh_driver extends uvm_driver #(fifo_enh_item);
    `uvm_component_utils(fifo_enh_driver)
    virtual fifo_if vif;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "Enhanced driver virtual interface not configured")
    endfunction

    task drive_write(fifo_enh_item tr);
      @(negedge vif.wr_clk);
      vif.wr_en = tr.wr_en;
      vif.wdata = tr.data;
      @(posedge vif.wr_clk);
      @(negedge vif.wr_clk);
      vif.wr_en = 0;
    endtask

    task drive_read(fifo_enh_item tr);
      @(negedge vif.rd_clk);
      vif.rd_en = tr.rd_en;
      @(posedge vif.rd_clk);
      @(negedge vif.rd_clk);
      vif.rd_en = 0;
    endtask

    task run_phase(uvm_phase phase);
      fifo_enh_item tr;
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

  class fifo_enh_monitor extends uvm_component;
    `uvm_component_utils(fifo_enh_monitor)
    virtual fifo_if vif;
    uvm_analysis_port #(fifo_enh_item) wr_ap;
    uvm_analysis_port #(fifo_enh_item) rd_ap;

    bit cov_wr_cmd, cov_rd_cmd, cov_full, cov_empty;

    covergroup fifo_activity_cg;
      option.per_instance = 1;
      cp_wr_cmd: coverpoint cov_wr_cmd { bins low = {0}; bins high = {1}; }
      cp_rd_cmd: coverpoint cov_rd_cmd { bins low = {0}; bins high = {1}; }
      cp_full: coverpoint cov_full { bins no = {0}; bins yes = {1}; }
      cp_empty: coverpoint cov_empty { bins no = {0}; bins yes = {1}; }
      wr_rd_cross: cross cov_wr_cmd, cov_rd_cmd;
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);
      wr_ap = new("wr_ap", this);
      rd_ap = new("rd_ap", this);
      fifo_activity_cg = new();
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "Enhanced monitor virtual interface not configured")
    endfunction

    task run_phase(uvm_phase phase);
      fork
        begin : write_side
          fifo_enh_item tr;
          forever begin
            @(posedge vif.wr_clk);
            if (vif.rst_n) begin
              cov_wr_cmd = vif.wr_en;
              cov_rd_cmd = vif.rd_en;
              cov_full = vif.full;
              cov_empty = vif.empty;
              fifo_activity_cg.sample();
              if (vif.wr_en && !vif.full) begin
                tr = fifo_enh_item::type_id::create("accepted_write");
                tr.wr_en = 1;
                tr.data = vif.wdata;
                tr.is_reset = 0;
                wr_ap.write(tr);
              end
            end
          end
        end

        begin : read_side
          fifo_enh_item tr;
          forever begin
            @(posedge vif.rd_clk);
            if (vif.rst_n) begin
              cov_wr_cmd = vif.wr_en;
              cov_rd_cmd = vif.rd_en;
              cov_full = vif.full;
              cov_empty = vif.empty;
              fifo_activity_cg.sample();
              if (vif.rd_en && !vif.empty) begin
                tr = fifo_enh_item::type_id::create("accepted_read");
                tr.rd_en = 1;
                tr.observed_data = vif.rdata;
                tr.is_reset = 0;
                rd_ap.write(tr);
              end
            end
          end
        end

        begin : reset_side
          fifo_enh_item tr;
          forever begin
            @(negedge vif.rst_n);
            tr = fifo_enh_item::type_id::create("reset_event");
            tr.is_reset = 1;
            wr_ap.write(tr);
          end
        end
      join
    endtask

    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      `uvm_info("ENH_COV",
        $sformatf("ACTIVITY_COVERAGE=%0.1f%%", fifo_activity_cg.get_coverage()),
        UVM_NONE)
    endfunction
  endclass

  class fifo_enh_scoreboard extends uvm_component;
    `uvm_component_utils(fifo_enh_scoreboard)
    uvm_analysis_imp_enh_wr #(fifo_enh_item, fifo_enh_scoreboard) wr_imp;
    uvm_analysis_imp_enh_rd #(fifo_enh_item, fifo_enh_scoreboard) rd_imp;

    bit [7:0] expected[$];
    int unsigned writes, reads, mismatches;
    int unsigned occupancy_sample;

    covergroup occupancy_cg;
      option.per_instance = 1;
      cp_occupancy: coverpoint occupancy_sample {
        bins empty = {0};
        bins low = {[1:4]};
        //bins medium = {[5:12]};
        bins mid_range = {[5:12]};
        bins high = {[13:16]};
      }
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);
      wr_imp = new("wr_imp", this);
      rd_imp = new("rd_imp", this);
      occupancy_cg = new();
    endfunction

    function void sample_occupancy();
      occupancy_sample = expected.size();
      occupancy_cg.sample();
    endfunction

    function void write_enh_wr(fifo_enh_item tr);
      if (tr.is_reset) begin
        expected.delete();
        sample_occupancy();
        `uvm_info("ENH_SCB", "Reference queue cleared by reset", UVM_MEDIUM)
      end
      else begin
        expected.push_back(tr.data);
        writes++;
        sample_occupancy();
      end
    endfunction

    function void write_enh_rd(fifo_enh_item tr);
      bit [7:0] exp_data;
      reads++;
      if (expected.size() == 0) begin
        mismatches++;
        `uvm_error("ENH_SCB", "Accepted DUT read while reference queue was empty")
      end
      else begin
        exp_data = expected.pop_front();
        if (exp_data !== tr.observed_data) begin
          mismatches++;
          `uvm_error("ENH_SCB",
            $sformatf("Data mismatch: expected=0x%02h actual=0x%02h",
                      exp_data, tr.observed_data))
        end
        sample_occupancy();
      end
    endfunction

    function void report_phase(uvm_phase phase);
      real occ_cov;
      super.report_phase(phase);
      occ_cov = occupancy_cg.get_coverage();
      `uvm_info("ENH_SCB",
        $sformatf("ENHANCED_SUMMARY Writes=%0d Reads=%0d Mismatches=%0d Remaining=%0d OCC_COV=%0.1f",
                  writes, reads, mismatches, expected.size(), occ_cov),
        UVM_NONE)
      if (mismatches != 0)
        `uvm_error("ENH_SCB", "Enhanced scoreboard found data errors")
      if (expected.size() != 0)
        `uvm_error("ENH_SCB", "Reference queue is not empty at end of test")
      if (occ_cov < 75.0)
        `uvm_error("ENH_COV",
          $sformatf("Occupancy coverage below 75%%: %0.1f%%", occ_cov))
    endfunction
  endclass

  class fifo_enh_agent extends uvm_agent;
    `uvm_component_utils(fifo_enh_agent)
    fifo_enh_driver driver;
    fifo_enh_monitor monitor;
    uvm_sequencer #(fifo_enh_item) sequencer;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      driver = fifo_enh_driver::type_id::create("driver", this);
      monitor = fifo_enh_monitor::type_id::create("monitor", this);
      sequencer = uvm_sequencer#(fifo_enh_item)::type_id::create("sequencer", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
  endclass

  class fifo_enh_env extends uvm_env;
    `uvm_component_utils(fifo_enh_env)
    fifo_enh_agent agent;
    fifo_enh_scoreboard scoreboard;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agent = fifo_enh_agent::type_id::create("agent", this);
      scoreboard = fifo_enh_scoreboard::type_id::create("scoreboard", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      agent.monitor.wr_ap.connect(scoreboard.wr_imp);
      agent.monitor.rd_ap.connect(scoreboard.rd_imp);
    endfunction
  endclass

  class fifo_enh_sequence extends uvm_sequence #(fifo_enh_item);
    `uvm_object_utils(fifo_enh_sequence)
    int unsigned random_transactions = 500;

    function new(string name = "fifo_enh_sequence");
      super.new(name);
    endfunction

    task send(bit wr, bit rd, bit [7:0] data);
      fifo_enh_item tr;
      tr = fifo_enh_item::type_id::create("tr");
      start_item(tr);
      tr.wr_en = wr;
      tr.rd_en = rd;
      tr.data = data;
      finish_item(tr);
    endtask

    task idle_cycles(int unsigned count);
      repeat (count) send(0, 0, 0);
    endtask

    task body();
      fifo_enh_item tr;

      `uvm_info("ENH_SEQ", "Directed fill/full test", UVM_MEDIUM)
      idle_cycles(3);
      for (int i = 0; i < 16; i++)
        send(1, 0, 8'(i));
      send(1, 0, 8'hEE); // overflow attempt
      idle_cycles(3);

      `uvm_info("ENH_SEQ", "Directed drain/empty test", UVM_MEDIUM)
      for (int i = 0; i < 16; i++)
        send(0, 1, 0);
      send(0, 1, 0); // underflow attempt
      idle_cycles(4);

      // Directed request combinations and CDC settling.
      send(0, 0, 0);
      send(1, 0, 8'hA5);
      idle_cycles(4);
      send(0, 1, 0);
      send(1, 0, 8'h5A);
      idle_cycles(4);
      send(1, 1, 8'hC3);
      idle_cycles(4);

      `uvm_info("ENH_SEQ", "Randomized read/write traffic", UVM_MEDIUM)
      repeat (random_transactions) begin
        tr = fifo_enh_item::type_id::create("random_tr");
        start_item(tr);
        if (!tr.randomize())
          `uvm_fatal("ENH_RAND", "Random transaction randomization failed")
        finish_item(tr);
      end

      // Drain all possible residual data (FIFO depth is 16).
      repeat (24)
        send(0, 1, 0);
      idle_cycles(6);
    endtask
  endclass

  class async_fifo_enhanced_test extends uvm_test;
    `uvm_component_utils(async_fifo_enhanced_test)
    fifo_enh_env env;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = fifo_enh_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);
      fifo_enh_sequence seq1, seq2;
      virtual fifo_if vif;

      phase.raise_objection(this);
      if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "Enhanced test virtual interface not configured")

      seq1 = fifo_enh_sequence::type_id::create("seq_before_reset");
      void'($value$plusargs("RANDOM_TRANSACTIONS=%d", seq1.random_transactions));
      seq1.start(env.agent.sequencer);

      // Mid-test reset while the sequence/driver is idle, then recovery.
      @(negedge vif.wr_clk);
      vif.rst_n = 0;
      repeat (4) @(posedge vif.wr_clk);
      @(negedge vif.wr_clk);
      vif.rst_n = 1;
      repeat (5) @(posedge vif.rd_clk);

      seq2 = fifo_enh_sequence::type_id::create("seq_after_reset");
      void'($value$plusargs("RANDOM_TRANSACTIONS=%d", seq2.random_transactions));
      seq2.start(env.agent.sequencer);

      repeat (10) @(posedge vif.wr_clk);
      `uvm_info("ENH_TEST", "ENHANCED_TEST_DONE", UVM_NONE)
      phase.drop_objection(this);
    endtask
  endclass
endpackage
