module async_fifo #(
  parameter int DATA_WIDTH = 8,
  parameter int ADDR_WIDTH = 4
) (
  input  logic                  wr_clk,
  input  logic                  rd_clk,
  input  logic                  rst_n,

  input  logic                  wr_en,
  input  logic [DATA_WIDTH-1:0] wdata,
  output logic                  full,

  input  logic                  rd_en,
  output logic [DATA_WIDTH-1:0] rdata,
  output logic                  empty
);

  localparam int DEPTH = (1 << ADDR_WIDTH);

  logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

  logic [ADDR_WIDTH:0] wbin, wgray;
  logic [ADDR_WIDTH:0] rbin, rgray;

  logic [ADDR_WIDTH:0] wbin_next, wgray_next;
  logic [ADDR_WIDTH:0] rbin_next, rgray_next;

  (* ASYNC_REG = "TRUE" *) logic [ADDR_WIDTH:0] rgray_w1, rgray_w2;
  (* ASYNC_REG = "TRUE" *) logic [ADDR_WIDTH:0] wgray_r1, wgray_r2;

  logic full_next;
  logic empty_next;

  always_comb begin
    wbin_next  = wbin + ((wr_en && !full) ? 1'b1 : 1'b0);
    wgray_next = (wbin_next >> 1) ^ wbin_next;

    rbin_next  = rbin + ((rd_en && !empty) ? 1'b1 : 1'b0);
    rgray_next = (rbin_next >> 1) ^ rbin_next;

    full_next =
      (wgray_next ==
       {~rgray_w2[ADDR_WIDTH:ADDR_WIDTH-1],
          rgray_w2[ADDR_WIDTH-2:0]});

    empty_next = (rgray_next == wgray_r2);
  end

  always_ff @(posedge wr_clk or negedge rst_n) begin
    if (!rst_n) begin
      wbin <= '0;
      wgray <= '0;
      full <= 1'b0;
    end else begin
      wbin <= wbin_next;
      wgray <= wgray_next;
      full <= full_next;

      if (wr_en && !full)
        mem[wbin[ADDR_WIDTH-1:0]] <= wdata;
    end
  end

  always_ff @(posedge rd_clk or negedge rst_n) begin
    if (!rst_n) begin
      rbin <= '0;
      rgray <= '0;
      empty <= 1'b1;
    end else begin
      rbin <= rbin_next;
      rgray <= rgray_next;
      empty <= empty_next;
    end
  end

  always_ff @(posedge wr_clk or negedge rst_n) begin
    if (!rst_n) begin
      rgray_w1 <= '0;
      rgray_w2 <= '0;
    end else begin
      rgray_w1 <= rgray;
      rgray_w2 <= rgray_w1;
    end
  end

  always_ff @(posedge rd_clk or negedge rst_n) begin
    if (!rst_n) begin
      wgray_r1 <= '0;
      wgray_r2 <= '0;
    end else begin
      wgray_r1 <= wgray;
      wgray_r2 <= wgray_r1;
    end
  end

  assign rdata = mem[rbin[ADDR_WIDTH-1:0]];

`ifndef SYNTHESIS
  property p_wgray_one_bit;
    @(posedge wr_clk) disable iff (!rst_n)
      $onehot0(wgray ^ $past(wgray));
  endproperty

  property p_rgray_one_bit;
    @(posedge rd_clk) disable iff (!rst_n)
      $onehot0(rgray ^ $past(rgray));
  endproperty

  assert property (p_wgray_one_bit)
    else $error("Write Gray pointer changed by more than one bit");

  assert property (p_rgray_one_bit)
    else $error("Read Gray pointer changed by more than one bit");
`endif

endmodule
