// Functional PLL model only. Timing/placement checks use the hardware primitive.
module Clock27(input clkin, output clkout, output locked);
    reg [5:0] count=0;
    always @(posedge clkin) if(!count[5]) count<=count+1'b1;
    assign locked=count[5];
    reg divided=0;
    always @(posedge clkin) divided<=~divided;
    assign clkout=divided;
endmodule
