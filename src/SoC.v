`default_nettype none

// CORE_COUNT cycle-synchronous CPUs share one instruction RAM, one data RAM,
// and one peripheral subsystem. The three-way voter selects the shared
// transaction from lanes 0, 1, and 2.
module SoC #(
    parameter RAM_FILE = "",
    parameter CLK_FREQ = 50_000_000,
    parameter BAUD_RATE = 9600,
    parameter RAM_ADDR_WIDTH = 13,
    parameter integer CORE_COUNT = 3  // must be at least three for this voter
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
  // Reserve the first 64 bytes of the top 256-byte MMIO area.
  localparam [31:0] TEST_BASE = (1 << (RAM_ADDR_WIDTH+2)) - 256;
  reg [2:0] fault_lanes;
  reg [31:0] fault_mask;
  reg [95:0] lane_snapshot;
  reg [31:0] vote_snapshot, sample_count;
  reg snapshot_valid;
  wire [95:0] injected_din;

  genvar lane;
  generate
    for (lane = 0; lane < CORE_COUNT; lane = lane + 1) begin : cpu_lane
      Core cpu (
          .rst(rst), .clk(clk), .ir(ir), .ram_dout(ram_dout),
          .pc(pc[lane*32 +: 32]), .ram_we(ram_we[lane*2 +: 2]),
          .ram_re(ram_re[lane*3 +: 3]), .ram_addr(ram_addr[lane*32 +: 32]),
          .ram_din(ram_din[lane*32 +: 32])
      );
      // Transient result-store injection, before the existing data voter.
      // Arithmetic and command handling remain C on all three CPUs.
      assign injected_din[lane*32 +:32] = ram_din[lane*32 +:32] ^
          ((fault_lanes[lane] && ram_addr[lane*32 +:32] == TEST_BASE+8 &&
            ram_we[lane*2 +:2] == 2'b11) ? fault_mask : 32'b0);
    end
  endgenerate

  // Three-way bitwise-majority voter. The core outputs above stay separate;
  // these are the only values allowed to reach shared RAMIO.
  wire [31:0] voted_pc;
  wire [1:0] voted_ram_we;
  wire [2:0] voted_ram_re;
  wire [31:0] voted_ram_addr;
  wire [31:0] voted_ram_din;
  wire [31:0] test_voted_din;

  assign voted_pc =
      (pc[31:0] & pc[63:32]) |
      (pc[31:0] & pc[95:64]) |
      (pc[63:32] & pc[95:64]);

  assign voted_ram_we =
      (ram_we[1:0] & ram_we[3:2]) |
      (ram_we[1:0] & ram_we[5:4]) |
      (ram_we[3:2] & ram_we[5:4]);

  assign voted_ram_re =
      (ram_re[2:0] & ram_re[5:3]) |
      (ram_re[2:0] & ram_re[8:6]) |
      (ram_re[5:3] & ram_re[8:6]);

  assign voted_ram_addr =
      (ram_addr[31:0] & ram_addr[63:32]) |
      (ram_addr[31:0] & ram_addr[95:64]) |
      (ram_addr[63:32] & ram_addr[95:64]);

  assign voted_ram_din =
      (ram_din[31:0] & ram_din[63:32]) |
      (ram_din[31:0] & ram_din[95:64]) |
      (ram_din[63:32] & ram_din[95:64]);

  // Only the diagnostic submission consumes injected data. Normal RAMIO
  // transactions use the unmodified vote above, since injection is gated to
  // an MMIO store that never writes RAM. Keeping that equivalent fast path
  // avoids putting address decode + XOR on RAM's half-cycle write path.
  assign test_voted_din =
      (injected_din[31:0] & injected_din[63:32]) |
      (injected_din[31:0] & injected_din[95:64]) |
      (injected_din[63:32] & injected_din[95:64]);

  // This aligned 64-byte range is an equality decode, avoiding two long
  // carry-chain comparisons on the CPU address-to-memory path.
  wire test_selected = voted_ram_addr[31:6] == (TEST_BASE >> 6);
  reg test_read;
  reg [5:0] test_read_offset;
  reg [31:0] test_dout;
  wire [31:0] memory_dout;
  wire [2:0] disagreement = {lane_snapshot[95:64] != vote_snapshot,
                            lane_snapshot[63:32] != vote_snapshot,
                            lane_snapshot[31:0] != vote_snapshot};
  assign ram_dout = test_read ? test_dout : memory_dout;
  always @(*) begin
    case (test_read_offset)
      0: test_dout = {29'b0,fault_lanes};
      4: test_dout = fault_mask;
      12: test_dout = vote_snapshot;
      16: test_dout = lane_snapshot[31:0];
      20: test_dout = lane_snapshot[63:32];
      24: test_dout = lane_snapshot[95:64];
      28: test_dout = {28'b0,snapshot_valid,disagreement};
      32: test_dout = sample_count;
      default: test_dout = 0;
    endcase
  end
  always @(posedge clk) begin
    if (rst) begin
      fault_lanes <= 0; fault_mask <= 0;
      lane_snapshot <= 0; vote_snapshot <= 0;
      sample_count <= 0; snapshot_valid <= 0;
      test_read <= 0; test_read_offset <= 0;
    end else begin
      // Match synchronous RAM's one-cycle read latency.
      test_read <= test_selected && voted_ram_re == 3'b111;
      test_read_offset <= voted_ram_addr[5:0];
      if (test_selected && voted_ram_we == 2'b11) begin
        case (voted_ram_addr[5:0])
          0: begin
            fault_lanes <= voted_ram_din[2:0];
            if (voted_ram_din[31]) begin
              lane_snapshot <= 0; vote_snapshot <= 0;
              sample_count <= 0; snapshot_valid <= 0;
            end
          end
          4: fault_mask <= voted_ram_din;
          8: begin
            lane_snapshot <= injected_din;
            vote_snapshot <= test_voted_din;
            sample_count <= sample_count+1'b1;
            snapshot_valid <= 1;
          end
          default: begin end
        endcase
      end
    end
  end

  RAMIO #(
      .ADDR_WIDTH(RAM_ADDR_WIDTH), .DATA_FILE(RAM_FILE),
      .CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE)
  ) ramio (
      .rst(rst), .clk(clk),
      .weA(test_selected ? 2'b0 : voted_ram_we),
      .reA(test_selected ? 3'b0 : voted_ram_re),
      .addrA(voted_ram_addr[RAM_ADDR_WIDTH+1:0]),
      .dinA(voted_ram_din), .doutA(memory_dout),
      .addrB(voted_pc[RAM_ADDR_WIDTH+1:0]), .doutB(ir),
      .led(led), .uart_tx(uart_tx), .uart_rx(uart_rx)
  );
endmodule

`default_nettype wire
