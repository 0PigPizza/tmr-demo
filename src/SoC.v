`default_nettype none

// CORE_COUNT cycle-synchronous CPUs share one instruction RAM, one data RAM,
// and one peripheral subsystem. RAMIO is connected only to lane 0 until a
// future voter selects a shared transaction.
module SoC #(
    parameter RAM_FILE = "",
    parameter CLK_FREQ = 50_000_000,
    parameter BAUD_RATE = 9600,
    parameter RAM_ADDR_WIDTH = 13,
    parameter integer CORE_COUNT = 3  // must be at least one
) (
    input wire rst,
    input wire clk,
    output wire [5:0] led,
    input wire uart_rx,
    output wire uart_tx,
    input wire btn
);
  // These packed buses expose each lane's future voter/comparator boundary.
  // syn_keep prevents duplicate-cell merging; syn_preserve in each Core
  // preserves lane state. RAMIO/RAM stay unannotated to retain BRAM/pROM.
  wire [CORE_COUNT*32-1:0] pc       /* synthesis syn_keep=1 */;
  wire [CORE_COUNT*2-1:0]  ram_we   /* synthesis syn_keep=1 */;
  wire [CORE_COUNT*3-1:0]  ram_re   /* synthesis syn_keep=1 */;
  wire [CORE_COUNT*32-1:0] ram_addr /* synthesis syn_keep=1 */;
  wire [CORE_COUNT*32-1:0] ram_din  /* synthesis syn_keep=1 */;
  wire [31:0] ir;
  wire [31:0] ram_dout;

  genvar lane;
  generate
    for (lane = 0; lane < CORE_COUNT; lane = lane + 1) begin : cpu_lane
      Core cpu (
          .rst(rst), .clk(clk), .ir(ir), .ram_dout(ram_dout),
          .pc(pc[lane*32 +: 32]), .ram_we(ram_we[lane*2 +: 2]),
          .ram_re(ram_re[lane*3 +: 3]), .ram_addr(ram_addr[lane*32 +: 32]),
          .ram_din(ram_din[lane*32 +: 32])
      );
    end
  endgenerate

  RAMIO #(
      .ADDR_WIDTH(RAM_ADDR_WIDTH), .DATA_FILE(RAM_FILE),
      .CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE)
  ) ramio (
      .rst(rst), .clk(clk),
      // Lane 0 is the sole shared-side driver until a voter is added.
      .weA(ram_we[1:0]), .reA(ram_re[2:0]),
      .addrA(ram_addr[RAM_ADDR_WIDTH+1:0]), .dinA(ram_din[31:0]), .doutA(ram_dout),
      .addrB(pc[RAM_ADDR_WIDTH+1:0]), .doutB(ir),
      .led(led), .uart_tx(uart_tx), .uart_rx(uart_rx)
  );
endmodule

`default_nettype wire
