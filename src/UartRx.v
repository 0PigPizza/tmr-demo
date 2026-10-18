`default_nettype none
// UART input is asynchronous. Synchronize it, validate the start/stop bits,
// and expose a stable complete byte rather than the shifting receive register.
module UartRx #(
    parameter CLK_FREQ=66_000_000,
    parameter BAUD_RATE=9600
) (
    input wire rst,clk,rx,go,
    output reg [7:0] data,
    output reg dr
);
    localparam integer BIT_TIME=CLK_FREQ/BAUD_RATE;
    localparam integer CW=BIT_TIME<2 ? 1 : $clog2(BIT_TIME);
    localparam [2:0] IDLE=0,START=1,BITS=2,STOP=3,ACK=4;
    (* async_reg="true" *) reg rx_meta,rx_sync;
    reg [2:0] state,bit_index;
    reg [CW-1:0] remaining;
    reg [7:0] shift;
    always @(posedge clk) begin
        if(rst) begin rx_meta<=1; rx_sync<=1; end
        else begin rx_meta<=rx; rx_sync<=rx_meta; end
    end
    always @(posedge clk) begin
        if(rst) begin
            state<=IDLE; bit_index<=0; remaining<=0;
            shift<=0; data<=0; dr<=0;
        end else begin
            case(state)
                IDLE: begin
                    dr<=0;
                    if(go && !rx_sync) begin
                        bit_index<=0;
                        if(BIT_TIME==1) begin remaining<=0; state<=BITS; end
                        else begin remaining<=BIT_TIME/2-1; state<=START; end
                    end
                end
                START: begin
                    if(remaining!=0) remaining<=remaining-1'b1;
                    else if(rx_sync) state<=IDLE; // Reject a false start.
                    else begin remaining<=BIT_TIME-1; state<=BITS; end
                end
                BITS: begin
                    if(remaining!=0) remaining<=remaining-1'b1;
                    else begin
                        shift[bit_index]<=rx_sync;
                        remaining<=BIT_TIME-1;
                        if(bit_index==7) state<=STOP;
                        else bit_index<=bit_index+1'b1;
                    end
                end
                STOP: begin
                    if(remaining!=0) remaining<=remaining-1'b1;
                    else if(rx_sync) begin
                        data<=shift; dr<=1; state<=ACK;
                    end else state<=IDLE; // Framing error: no partial byte.
                end
                ACK: begin
                    if(!go) begin dr<=0; state<=IDLE; end
                end
                default: begin state<=IDLE; dr<=0; end
            endcase
        end
    end
endmodule
`default_nettype wire
