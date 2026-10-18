// Temporary UART-only diagnostic: isolates the receiver from CPU/RAMIO/C.
module SerialEcho(input sys_clk,input uart_rx,output uart_tx,output [5:0] led);
  wire clk,locked;
  Clock27 clock_source(.clkin(sys_clk),.clkout(clk),.locked(locked));
  reg [11:0] startup=0;
  always @(posedge clk) if(!locked) startup<=0; else if(!startup[11]) startup<=startup+1'b1;
  wire rst=!locked || !startup[11];
  wire [7:0] rx_data;
  wire rx_dr,tx_busy;
  reg rx_go,tx_go;
  reg [7:0] tx_data;
  assign led=~tx_data[5:0];
  UartRx #(.CLK_FREQ(13500000),.BAUD_RATE(57600)) receiver(.rst(rst),.clk(clk),.rx(uart_rx),.go(rx_go),.data(rx_data),.dr(rx_dr));
  UartTx #(.CLK_FREQ(13500000),.BAUD_RATE(57600)) sender(.rst(rst),.clk(clk),.data(tx_data),.go(tx_go),.tx(uart_tx),.bsy(tx_busy));
  always @(posedge clk) begin
    if(rst) begin rx_go<=1;tx_go<=0;tx_data<=0;end
    else begin
      if(!rx_go) rx_go<=1;
      if(tx_go && !tx_busy) tx_go<=0;
      if(rx_dr && rx_go && !tx_go && !tx_busy) begin
        tx_data<=rx_data;tx_go<=1;rx_go<=0;
      end
    end
  end
endmodule
