package fifo_phase2_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  typedef enum bit [1:0] {
    PH2_WRITE = 2'd0,
    PH2_READ  = 2'd1,
    PH2_RESET = 2'd2
  } fifo_phase2_event_e;

  class fifo_phase2_event extends uvm_sequence_item;
    fifo_phase2_event_e kind;
    bit [7:0] data;
    bit full;
    bit empty;
    bit wr_req;
    bit rd_req;

    `uvm_object_utils_begin(fifo_phase2_event)
      `uvm_field_enum(fifo_phase2_event_e, kind, UVM_ALL_ON)
      `uvm_field_int(data, UVM_ALL_ON)
      `uvm_field_int(full, UVM_ALL_ON)
      `uvm_field_int(empty, UVM_ALL_ON)
      `uvm_field_int(wr_req, UVM_ALL_ON)
      `uvm_field_int(rd_req, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "fifo_phase2_event");
      super.new(name);
    endfunction
  endclass

  class fifo_phase2_wr_item extends uvm_sequence_item;
    rand bit en;
    rand bit [7:0] data;
    `uvm_object_utils_begin(fifo_phase2_wr_item)
      `uvm_field_int(en, UVM_ALL_ON)
      `uvm_field_int(data, UVM_ALL_ON)
    `uvm_object_utils_end
    function new(string name = "fifo_phase2_wr_item");
      super.new(name);
    endfunction
  endclass

  class fifo_phase2_rd_item extends uvm_sequence_item;
    rand bit en;
    `uvm_object_utils_begin(fifo_phase2_rd_item)
      `uvm_field_int(en, UVM_ALL_ON)
    `uvm_object_utils_end
    function new(string name = "fifo_phase2_rd_item");
      super.new(name);
    endfunction
  endclass

  class fifo_phase2_wr_driver extends uvm_driver #(fifo_phase2_wr_item);
    `uvm_component_utils(fifo_phase2_wr_driver)
    virtual fifo_if vif;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("PH2_NOVIF", "Write driver virtual interface not configured")
    endfunction

    task run_phase(uvm_phase phase);
      fifo_phase2_wr_item tr;
      vif.wr_en = 0;
      vif.wdata = '0;
      forever begin
        seq_item_port.get_next_item(tr);
        wait (vif.rst_n === 1'b1);
        @(negedge vif.wr_clk);
        vif.wdata = tr.data;
        vif.wr_en = tr.en;
        @(negedge vif.wr_clk);
        vif.wr_en = 0;
        seq_item_port.item_done();
      end
    endtask
  endclass

  class fifo_phase2_rd_driver extends uvm_driver #(fifo_phase2_rd_item);
    `uvm_component_utils(fifo_phase2_rd_driver)
    virtual fifo_if vif;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("PH2_NOVIF", "Read driver virtual interface not configured")
    endfunction

    task run_phase(uvm_phase phase);
      fifo_phase2_rd_item tr;
      vif.rd_en = 0;
      forever begin
        seq_item_port.get_next_item(tr);
        wait (vif.rst_n === 1'b1);
        @(negedge vif.rd_clk);
        vif.rd_en = tr.en;
        @(negedge vif.rd_clk);
        vif.rd_en = 0;
        seq_item_port.item_done();
      end
    endtask
  endclass

  class fifo_phase2_monitor extends uvm_component;
    `uvm_component_utils(fifo_phase2_monitor)
    virtual fifo_if vif;
    uvm_analysis_port #(fifo_phase2_event) event_ap;

    bit cov_full, cov_empty, cov_wr_req, cov_rd_req;

    covergroup status_cg;
      option.per_instance = 1;
      cp_full:  coverpoint cov_full  { bins deasserted = {0}; bins asserted = {1}; }
      cp_empty: coverpoint cov_empty { bins deasserted = {0}; bins asserted = {1}; }
      cp_wr:    coverpoint cov_wr_req { bins inactive = {0}; bins active = {1}; }
      cp_rd:    coverpoint cov_rd_req { bins inactive = {0}; bins active = {1}; }
      request_cross: cross cp_wr, cp_rd;
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);
      event_ap = new("event_ap", this);
      status_cg = new();
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("PH2_NOVIF", "Monitor virtual interface not configured")
    endfunction

    task run_phase(uvm_phase phase);
      fork
        begin : write_clock_monitor
          fifo_phase2_event ev;
          forever begin
            @(posedge vif.wr_clk);
            if (vif.rst_n === 1'b1) begin
              cov_full = vif.full;
              cov_empty = vif.empty;
              cov_wr_req = vif.wr_en;
              cov_rd_req = vif.rd_en;
              status_cg.sample();
              if (vif.wr_en && !vif.full) begin
                ev = fifo_phase2_event::type_id::create("accepted_write");
                ev.kind = PH2_WRITE;
                ev.data = vif.wdata;
                ev.full = vif.full;
                ev.empty = vif.empty;
                ev.wr_req = vif.wr_en;
                ev.rd_req = vif.rd_en;
                event_ap.write(ev);
              end
            end
          end
        end

        begin : read_clock_monitor
          fifo_phase2_event ev;
          forever begin
            @(posedge vif.rd_clk);
            if (vif.rst_n === 1'b1) begin
              cov_full = vif.full;
              cov_empty = vif.empty;
              cov_wr_req = vif.wr_en;
              cov_rd_req = vif.rd_en;
              status_cg.sample();
              if (vif.rd_en && !vif.empty) begin
                ev = fifo_phase2_event::type_id::create("accepted_read");
                ev.kind = PH2_READ;
                // rdata is asynchronous/combinational from the current read pointer.
                // Sampling at the active read edge, before NBA pointer updates,
                // captures the word being consumed.
                ev.data = vif.rdata;
                ev.full = vif.full;
                ev.empty = vif.empty;
                ev.wr_req = vif.wr_en;
                ev.rd_req = vif.rd_en;
                event_ap.write(ev);
              end
            end
          end
        end

        begin : reset_monitor
          fifo_phase2_event ev;
          forever begin
            @(negedge vif.rst_n);
            ev = fifo_phase2_event::type_id::create("reset_event");
            ev.kind = PH2_RESET;
            ev.full = vif.full;
            ev.empty = vif.empty;
            event_ap.write(ev);
          end
        end
      join
    endtask

    function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      `uvm_info("PH2_MON_COV",
        $sformatf("STATUS_COVERAGE=%0.1f%%", status_cg.get_coverage()), UVM_NONE)
    endfunction
  endclass

  class fifo_phase2_scoreboard extends uvm_component;
    `uvm_component_utils(fifo_phase2_scoreboard)

    uvm_tlm_analysis_fifo #(fifo_phase2_event) event_fifo;
    bit [7:0] expected[$];

    int unsigned accepted_writes;
    int unsigned accepted_reads;
    int unsigned mismatches;
    int unsigned reset_count;
    int unsigned unexpected_empty_reads;

    int unsigned occupancy_sample;
    bit [7:0] data_sample;

    covergroup occupancy_cg;
      option.per_instance = 1;
      cp_occupancy: coverpoint occupancy_sample {
        bins empty = {0};
        bins low = {[1:4]};
        bins mid_range = {[5:12]};
        bins high = {[13:16]};
        illegal_bins beyond_depth = {[17:$]};
      }
    endgroup

    covergroup data_cg;
      option.per_instance = 1;
      cp_data: coverpoint data_sample {
        bins all_zero = {8'h00};
        bins all_one = {8'hFF};
        bins alternating_aa = {8'hAA};
        bins alternating_55 = {8'h55};
        bins walking_ones[] = {8'h01,8'h02,8'h04,8'h08,8'h10,8'h20,8'h40,8'h80};
        bins walking_zeros[] = {8'hFE,8'hFD,8'hFB,8'hF7,8'hEF,8'hDF,8'hBF,8'h7F};
        bins other = default;
      }
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);
      event_fifo = new("event_fifo", this);
      occupancy_cg = new();
      data_cg = new();
    endfunction

    function void sample_occupancy();
      occupancy_sample = expected.size();
      occupancy_cg.sample();
    endfunction

    task run_phase(uvm_phase phase);
      fifo_phase2_event ev;
      bit [7:0] exp_data;
      forever begin
        event_fifo.get(ev);
        case (ev.kind)
          PH2_RESET: begin
            expected.delete();
            reset_count++;
            sample_occupancy();
            `uvm_info("PH2_SCB", "Reset event: reference FIFO flushed", UVM_MEDIUM)
          end

          PH2_WRITE: begin
            expected.push_back(ev.data);
            accepted_writes++;
            data_sample = ev.data;
            data_cg.sample();
            sample_occupancy();
          end

          PH2_READ: begin
            accepted_reads++;
            if (expected.size() == 0) begin
              mismatches++;
              unexpected_empty_reads++;
              `uvm_error("PH2_SCB",
                "DUT accepted a read while the reference FIFO was empty")
            end
            else begin
              exp_data = expected.pop_front();
              if (exp_data !== ev.data) begin
                mismatches++;
                `uvm_error("PH2_SCB",
                  $sformatf("Read mismatch: expected=0x%02h actual=0x%02h",
                            exp_data, ev.data))
              end
              sample_occupancy();
            end
          end

          default: `uvm_error("PH2_SCB", "Unknown scoreboard event")
        endcase
      end
    endtask

    function void report_phase(uvm_phase phase);
      real occ_cov;
      real data_cov;
      super.report_phase(phase);
      occ_cov = occupancy_cg.get_coverage();
      data_cov = data_cg.get_coverage();
      `uvm_info("PHASE2_SUMMARY",
        $sformatf("Writes=%0d Reads=%0d Mismatches=%0d Remaining=%0d Resets=%0d EmptyReadErrors=%0d OCC_COV=%0.1f DATA_COV=%0.1f",
          accepted_writes, accepted_reads, mismatches, expected.size(),
          reset_count, unexpected_empty_reads, occ_cov, data_cov), UVM_NONE)

      if (mismatches != 0)
        `uvm_error("PH2_SCB", "Scoreboard mismatch count is non-zero")
      if (expected.size() != 0)
        `uvm_error("PH2_SCB", "Reference FIFO is not empty at end of test")
    endfunction
  endclass

  class fifo_phase2_agent extends uvm_agent;
    `uvm_component_utils(fifo_phase2_agent)
    fifo_phase2_wr_driver wr_driver;
    fifo_phase2_rd_driver rd_driver;
    fifo_phase2_monitor monitor;
    uvm_sequencer #(fifo_phase2_wr_item) wr_sequencer;
    uvm_sequencer #(fifo_phase2_rd_item) rd_sequencer;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      wr_driver = fifo_phase2_wr_driver::type_id::create("wr_driver", this);
      rd_driver = fifo_phase2_rd_driver::type_id::create("rd_driver", this);
      monitor = fifo_phase2_monitor::type_id::create("monitor", this);
      wr_sequencer = uvm_sequencer#(fifo_phase2_wr_item)::type_id::create("wr_sequencer", this);
      rd_sequencer = uvm_sequencer#(fifo_phase2_rd_item)::type_id::create("rd_sequencer", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      wr_driver.seq_item_port.connect(wr_sequencer.seq_item_export);
      rd_driver.seq_item_port.connect(rd_sequencer.seq_item_export);
    endfunction
  endclass

  class fifo_phase2_env extends uvm_env;
    `uvm_component_utils(fifo_phase2_env)
    fifo_phase2_agent agent;
    fifo_phase2_scoreboard scoreboard;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agent = fifo_phase2_agent::type_id::create("agent", this);
      scoreboard = fifo_phase2_scoreboard::type_id::create("scoreboard", this);
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      agent.monitor.event_ap.connect(scoreboard.event_fifo.analysis_export);
    endfunction
  endclass

  class fifo_phase2_write_sequence extends uvm_sequence #(fifo_phase2_wr_item);
    `uvm_object_utils(fifo_phase2_write_sequence)
    int unsigned count = 1;
    bit random_data = 0;
    bit random_enable = 0;
    bit [7:0] fixed_data = 0;
    bit [7:0] start_data = 0;

    function new(string name = "fifo_phase2_write_sequence");
      super.new(name);
    endfunction

    task body();
      fifo_phase2_wr_item tr;
      for (int unsigned i = 0; i < count; i++) begin
        tr = fifo_phase2_wr_item::type_id::create($sformatf("wr_%0d", i));
        start_item(tr);
        if (random_data) begin
          if (!tr.randomize() with { data inside {[8'h00:8'hFF]}; })
            `uvm_fatal("PH2_RAND", "Write data randomization failed")
        end
        else begin
          tr.data = fixed_data + start_data + 8'(i);
          tr.en = 1;
        end
        if (random_enable) begin
          if (!tr.randomize(en) with { en dist {1 := 75, 0 := 25}; })
            `uvm_fatal("PH2_RAND", "Write enable randomization failed")
        end
        else tr.en = 1;
        finish_item(tr);
      end
    endtask
  endclass

  class fifo_phase2_read_sequence extends uvm_sequence #(fifo_phase2_rd_item);
    `uvm_object_utils(fifo_phase2_read_sequence)
    int unsigned count = 1;
    bit random_enable = 0;

    function new(string name = "fifo_phase2_read_sequence");
      super.new(name);
    endfunction

    task body();
      fifo_phase2_rd_item tr;
      for (int unsigned i = 0; i < count; i++) begin
        tr = fifo_phase2_rd_item::type_id::create($sformatf("rd_%0d", i));
        start_item(tr);
        if (random_enable) begin
          if (!tr.randomize() with { en dist {1 := 75, 0 := 25}; })
            `uvm_fatal("PH2_RAND", "Read enable randomization failed")
        end
        else tr.en = 1;
        finish_item(tr);
      end
    endtask
  endclass

  class async_fifo_phase2_test extends uvm_test;
    `uvm_component_utils(async_fifo_phase2_test)
    fifo_phase2_env env;
    virtual fifo_if vif;

    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = fifo_phase2_env::type_id::create("env", this);
      if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("PH2_NOVIF", "Test virtual interface not configured")
    endfunction

    task do_writes(int unsigned n, bit rand_data = 0,
                   bit rand_en = 0, bit [7:0] base = 0);
      fifo_phase2_write_sequence s;
      s = fifo_phase2_write_sequence::type_id::create("write_seq");
      s.count = n;
      s.random_data = rand_data;
      s.random_enable = rand_en;
      s.fixed_data = base;
      s.start(env.agent.wr_sequencer);
    endtask

    task do_reads(int unsigned n, bit rand_en = 0);
      fifo_phase2_read_sequence s;
      s = fifo_phase2_read_sequence::type_id::create("read_seq");
      s.count = n;
      s.random_enable = rand_en;
      s.start(env.agent.rd_sequencer);
    endtask

    task wait_for_full();
      fork
        begin wait (vif.full === 1'b1); end
        begin #10000; `uvm_fatal("PH2_TIMEOUT", "Timed out waiting for full") end
      join_any
      disable fork;
    endtask

    task wait_for_not_empty();
      fork
        begin wait (vif.empty === 1'b0); end
        begin #10000; `uvm_fatal("PH2_TIMEOUT", "Timed out waiting for not-empty") end
      join_any
      disable fork;
    endtask

    task wait_for_empty();
      fork
        begin wait (vif.empty === 1'b1); end
        begin #10000; `uvm_fatal("PH2_TIMEOUT", "Timed out waiting for empty") end
      join_any
      disable fork;
    endtask

    task directed_full_empty_test();
      `uvm_info("PH2_TEST", "Directed full/overflow and empty/underflow", UVM_MEDIUM)
      do_writes(16, 0, 0, 8'h10);
      wait_for_full();
      do_writes(1, 0, 0, 8'hEE); // blocked overflow request
      do_reads(16);
      wait_for_empty();
      do_reads(1);               // blocked underflow request
    endtask

    task data_pattern_test();
      bit [7:0] patterns[18];
      patterns[0] = 8'h00;
      patterns[1] = 8'hFF;
      patterns[2] = 8'hAA;
      patterns[3] = 8'h55;
      for (int i = 0; i < 8; i++) patterns[4+i] = 8'(1 << i);
      for (int i = 0; i < 8; i++) patterns[12+i] = ~8'(1 << i);

      `uvm_info("PH2_TEST", "Data integrity pattern tests", UVM_MEDIUM)
      foreach (patterns[i]) begin
        do_writes(1, 0, 0, patterns[i]);
        wait_for_not_empty();
        do_reads(1);
        wait_for_empty();
      end
    endtask

    task pointer_wraparound_test();
      `uvm_info("PH2_TEST", "Repeated fill/drain for pointer wraparound", UVM_MEDIUM)
      repeat (4) begin
        do_writes(16, 1, 0, 0);
        wait_for_full();
        do_reads(16);
        wait_for_empty();
      end
    endtask

    task active_reset_test();
      fifo_phase2_write_sequence ws;
      fifo_phase2_read_sequence rs;
      `uvm_info("PH2_TEST", "Reset while independent traffic is active", UVM_MEDIUM)
      ws = fifo_phase2_write_sequence::type_id::create("reset_stress_wr");
      rs = fifo_phase2_read_sequence::type_id::create("reset_stress_rd");
      ws.count = 120;
      ws.random_data = 1;
      ws.random_enable = 1;
      rs.count = 120;
      rs.random_enable = 1;

      fork
        ws.start(env.agent.wr_sequencer);
        rs.start(env.agent.rd_sequencer);
        begin
          repeat (7) @(posedge vif.wr_clk);
          #1 vif.rst_n = 0;
          repeat (4) @(posedge vif.wr_clk);
          #1 vif.rst_n = 1;
        end
      join
      // Drain anything written after reset; blocked empty reads are harmless.
      do_reads(48);
      repeat (6) @(posedge vif.rd_clk);
      wait_for_empty();
    endtask

    task concurrent_random_test();
      fifo_phase2_write_sequence ws;
      fifo_phase2_read_sequence rs;
      `uvm_info("PH2_TEST", "Independent concurrent randomized traffic", UVM_MEDIUM)
      ws = fifo_phase2_write_sequence::type_id::create("random_wr");
      rs = fifo_phase2_read_sequence::type_id::create("random_rd");
      ws.count = 600;
      ws.random_data = 1;
      ws.random_enable = 1;
      rs.count = 600;
      rs.random_enable = 1;
      fork
        ws.start(env.agent.wr_sequencer);
        rs.start(env.agent.rd_sequencer);
      join
      do_reads(48);
      repeat (6) @(posedge vif.rd_clk);
      wait_for_empty();
    endtask

    task run_phase(uvm_phase phase);
      phase.raise_objection(this);
      wait (vif.rst_n === 1'b1);
      repeat (5) @(posedge vif.wr_clk);
      directed_full_empty_test();
      data_pattern_test();
      pointer_wraparound_test();
      active_reset_test();
      concurrent_random_test();
      repeat (10) @(posedge vif.rd_clk);
      `uvm_info("PH2_TEST", "PHASE2_TEST_DONE", UVM_NONE)
      phase.drop_objection(this);
    endtask
  endclass
endpackage
