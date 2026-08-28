`default_nettype none
//`define DBG

`include "Configuration.v"

module Top #(
    parameter integer CORE_COUNT = `CPU_CORE_COUNT
) (
    input wire sys_clk,  // 27 MHz
    input wire sys_rst,
    output wire [5:0] led,
    input wire uart_rx,
    output wire uart_tx,
    input wire btn1
);

  // Generate a deterministic reset immediately after configuration.  This
  // lets the shared system boot without a button press; all lockstep cores
  // receive this one common active-high reset.
  // Gowin's configuration GSR initializes registers to zero. Count upward
  // from that hardware-defined state, then release reset after 128 clocks.
  reg [7:0] startup_reset_count;
  always @(posedge sys_clk) begin
    if (!startup_reset_count[7]) begin
      startup_reset_count <= startup_reset_count + 1'b1;
    end
  end
  wire rst = !startup_reset_count[7];

  SoC #(
      .CLK_FREQ(27_000_000),
      .RAM_FILE(`RAM_FILE),
      .RAM_ADDR_WIDTH(`RAM_ADDR_WIDTH),
      .BAUD_RATE(`UART_BAUD_RATE),
      .CORE_COUNT(CORE_COUNT)
  ) soc (
      .clk(sys_clk),
      .rst(rst),
      .led(led),
      .uart_rx(uart_rx),
      .uart_tx(uart_tx),
      .btn(btn1)
  );

endmodule

`undef DBG
`default_nettype wire
