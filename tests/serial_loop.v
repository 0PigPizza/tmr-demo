// Temporary hardware diagnostic only; no CPU or arithmetic.
module SerialLoop(input uart_rx, output uart_tx, output [5:0] led);
  assign uart_tx=uart_rx;
  assign led={5'b10101,uart_rx};
endmodule
