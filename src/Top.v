`default_nettype none
//`define DBG

`include "Configuration.v"

module Top #(
    parameter integer CORE_COUNT = `CPU_CORE_COUNT,
    parameter integer BAUD_RATE = `UART_BAUD_RATE
) (
    input wire sys_clk,  // 27 MHz
    input wire sys_rst,
    output wire [5:0] led,
    input wire uart_rx,
    output wire uart_tx,
    input wire btn1
);

  wire clk;
  wire pll_locked;
  Clock27 clock_source(.clkin(sys_clk),.clkout(clk),.locked(pll_locked));
  // Assert reset on PLL unlock; release only after 128 stable system clocks.
  // A fresh lock sequence also resets warm SRAM configuration reliably.
  reg [7:0] startup_reset_count = 0;
  always @(posedge clk or negedge pll_locked) begin
    if (!pll_locked) startup_reset_count <= 0;
    else if (sys_rst) startup_reset_count <= 0;
    else if (!startup_reset_count[7]) begin
      startup_reset_count <= startup_reset_count + 1'b1;
    end
  end
  wire rst = !pll_locked || !startup_reset_count[7];

  SoC #(
      .CLK_FREQ(`SYSTEM_CLOCK_FREQ),
      .RAM_FILE(`RAM_FILE),
      .RAM_ADDR_WIDTH(`RAM_ADDR_WIDTH),
      .BAUD_RATE(BAUD_RATE),
      .CORE_COUNT(CORE_COUNT)
  ) soc (
      .clk(clk),
      .rst(rst),
      .led(led),
      .uart_rx(uart_rx),
      .uart_tx(uart_tx),
      .btn(btn1)
  );

endmodule

`undef DBG
`default_nettype wire
