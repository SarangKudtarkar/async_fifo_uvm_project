interface fifo_if(input logic wr_clk, input logic rd_clk);

  logic rst_n;

  logic wr_en;
  logic [7:0] wdata;
  logic full;

  logic rd_en;
  logic [7:0] rdata;
  logic empty;

endinterface
