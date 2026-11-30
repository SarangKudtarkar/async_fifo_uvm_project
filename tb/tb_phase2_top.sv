module tb_phase2_top;
  import uvm_pkg::*;
  import fifo_phase2_pkg::*;

  logic wr_clk = 0;
  logic rd_clk = 0;
  always #5 wr_clk = ~wr_clk;
  always #7 rd_clk = ~rd_clk;

  fifo_if vif(wr_clk, rd_clk);

  async_fifo #(.DATA_WIDTH(8), .ADDR_WIDTH(4)) dut (
    .wr_clk(wr_clk), .rd_clk(rd_clk), .rst_n(vif.rst_n),
    .wr_en(vif.wr_en), .wdata(vif.wdata), .full(vif.full),
    .rd_en(vif.rd_en), .rdata(vif.rdata), .empty(vif.empty)
  );

  initial begin
    vif.rst_n = 0;
    vif.wr_en = 0;
    vif.rd_en = 0;
    vif.wdata = '0;
    uvm_config_db#(virtual fifo_if)::set(null, "*", "vif", vif);
    #100;
    vif.rst_n = 1;
  end

  // A blocked write/read request must not advance its local binary pointer.
  // The consequent samples at the next active edge, before that edge's NBA update.
`ifndef SYNTHESIS
  property p_blocked_write_does_not_advance;
    @(posedge wr_clk) disable iff (!vif.rst_n)
      (vif.wr_en && vif.full) |=> (dut.wbin == $past(dut.wbin));
  endproperty

  property p_blocked_read_does_not_advance;
    @(posedge rd_clk) disable iff (!vif.rst_n)
      (vif.rd_en && vif.empty) |=> (dut.rbin == $past(dut.rbin));
  endproperty

  assert property (p_blocked_write_does_not_advance)
    else $error("PH2_ASSERT: write pointer advanced on a full FIFO request");

  assert property (p_blocked_read_does_not_advance)
    else $error("PH2_ASSERT: read pointer advanced on an empty FIFO request");
`endif

  initial run_test("async_fifo_phase2_test");

  initial begin
    #2000000;
    $fatal(1, "Phase 2 simulation watchdog timeout");
  end
endmodule
