// Open-source primitive instantiation: 27 MHz in, 13.5 MHz out, 864 MHz VCO.
// Route the onboard oscillator through its dedicated PLL input to the clock tree.
module Clock27(input clkin, output clkout, output locked);
    rPLL #(.FCLKIN("27"), .IDIV_SEL(1), .FBDIV_SEL(0), .ODIV_SEL(64),
           .DEVICE("GW2AR-18C")) pll(
        .CLKIN(clkin), .CLKOUT(clkout), .LOCK(locked),
        .RESET(1'b0), .RESET_P(1'b0), .CLKFB(1'b0),
        .FBDSEL(6'b0), .IDSEL(6'b0), .ODSEL(6'b0),
        .PSDA(4'b0), .DUTYDA(4'b0), .FDLY(4'b0));
endmodule
