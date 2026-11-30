module tb_top;

  import uvm_pkg::*;
  import fifo_pkg::*;

  logic wr_clk = 0;
  logic rd_clk = 0;

  always #5 wr_clk = ~wr_clk;
  always #7 rd_clk = ~rd_clk;

  fifo_if vif(wr_clk, rd_clk);

  async_fifo #(
    .DATA_WIDTH(8),
    .ADDR_WIDTH(4)
  ) dut (
    .wr_clk(wr_clk),
    .rd_clk(rd_clk),
    .rst_n(vif.rst_n),

    .wr_en(vif.wr_en),
    .wdata(vif.wdata),
    .full(vif.full),

    .rd_en(vif.rd_en),
    .rdata(vif.rdata),
    .empty(vif.empty)
  );

  initial begin

    vif.rst_n = 0;
    vif.wr_en = 0;
    vif.rd_en = 0;
    vif.wdata = 0;

    uvm_config_db#(virtual fifo_if)::set(
      null, "*", "vif", vif
    );

    #100;
    vif.rst_n = 1;

  end

  initial begin
    run_test("async_fifo_test");
  end

  initial begin
    #200000;
    $fatal(1, "Simulation watchdog timeout");
  end

endmodule
