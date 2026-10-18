// Reusable RV32I lockstep core. Memory and peripherals deliberately live
// outside this module so SoC can replicate cores while sharing one RAMIO.
`default_nettype none

module Core (
    input wire rst,
    input wire clk,
    input wire [31:0] ir,
    input wire [31:0] ram_dout,
    output reg [31:0] pc /* synthesis syn_keep=1 */,
    output reg [1:0] ram_we /* synthesis syn_keep=1 */,
    output reg [2:0] ram_re /* synthesis syn_keep=1 */,
    output reg [31:0] ram_addr /* synthesis syn_keep=1 */,
    output reg [31:0] ram_din /* synthesis syn_keep=1 */
) /* synthesis syn_preserve=1 */;
  reg [31:0] pc_nxt;
  reg [31:0] pc_ir;
  wire [6:0] opcode = ir[6:0];
  wire [4:0] rd = ir[11:7];
  wire [2:0] funct3 = ir[14:12];
  wire [4:0] rs1 = ir[19:15];
  wire [4:0] rs2 = ir[24:20];
  wire signed [31:0] I_imm12 = {{20{ir[31]}}, ir[31:20]};
  wire [31:0] U_imm20 = {ir[31:12], {12{1'b0}}};
  wire signed [31:0] S_imm12 = {{20{ir[31]}}, ir[31:25], ir[11:7]};
  wire signed [31:0] B_imm12 = {{20{ir[31]}}, ir[7], ir[30:25], ir[11:8], 1'b0};
  wire signed [31:0] J_imm20 = {{12{ir[31]}}, ir[19:12], ir[20], ir[30:21], 1'b0};
  reg [31:0] regs_rd_wd;
  reg regs_rd_we;
  wire signed [31:0] regs_rd1;
  wire signed [31:0] regs_rd2;
  reg is_ld;
  reg [4:0] ld_rd;
  reg regs_we3;
  reg signed [31:0] rs1_dat;
  reg signed [31:0] rs2_dat;
  reg bubble;
  reg is_bubble;

  always @(*) begin
    regs_rd_we = 0;
    regs_rd_wd = 0;
    ram_addr = 0;
    ram_din = 0;
    ram_we = 0;
    ram_re = 0;
    is_ld = 0;
    bubble = 0;
    rs1_dat = 0;
    rs2_dat = 0;
    pc_nxt = pc + 4;
    if (!is_bubble && !rst) begin
      // Forward a load result because RAMIO returns data one cycle later.
      rs1_dat = regs_we3 && rs1 == ld_rd ? ram_dout : regs_rd1;
      rs2_dat = regs_we3 && rs2 == ld_rd ? ram_dout : regs_rd2;
      case (opcode)
        7'b0110111: begin regs_rd_wd = U_imm20; regs_rd_we = 1; end // LUI
        7'b0010011: begin // logical ops immediate
          regs_rd_we = 1;
          case (funct3)
            3'b000: regs_rd_wd = rs1_dat + I_imm12; // ADDI
            3'b010: regs_rd_wd = rs1_dat < I_imm12; // SLTI
            3'b011: regs_rd_wd = $unsigned(rs1_dat) < $unsigned(I_imm12); // SLTIU
            3'b100: regs_rd_wd = rs1_dat ^ I_imm12; // XORI
            3'b110: regs_rd_wd = rs1_dat | I_imm12; // ORI
            3'b111: regs_rd_wd = rs1_dat & I_imm12; // ANDI
            3'b001: regs_rd_wd = rs1_dat << rs2; // SLLI
            3'b101: regs_rd_wd = ir[30] ? rs1_dat >>> rs2 : rs1_dat >> rs2; // SRLI/SRAI
          endcase
        end
        7'b0110011: begin // logical ops
          regs_rd_we = 1;
          case (funct3)
            3'b000: regs_rd_wd = ir[30] ? rs1_dat - rs2_dat : rs1_dat + rs2_dat; // ADD/SUB
            3'b001: regs_rd_wd = rs1_dat << rs2_dat[4:0]; // SLL
            3'b010: regs_rd_wd = rs1_dat < rs2_dat; // SLT
            3'b011: regs_rd_wd = $unsigned(rs1_dat) < $unsigned(rs2_dat); // SLTU
            3'b100: regs_rd_wd = rs1_dat ^ rs2_dat; // XOR
            3'b101: regs_rd_wd = ir[30] ? rs1_dat >>> rs2_dat[4:0] : rs1_dat >> rs2_dat[4:0]; // SRL/SRA
            3'b110: regs_rd_wd = rs1_dat | rs2_dat; // OR
            3'b111: regs_rd_wd = rs1_dat & rs2_dat; // AND
          endcase
        end
        7'b0100011: begin // store
          ram_addr = rs1_dat + S_imm12;
          ram_din = rs2_dat;
          case (funct3)
            3'b000: ram_we = 2'b01; // SB
            3'b001: ram_we = 2'b10; // SH
            3'b010: ram_we = 2'b11; // SW
          endcase
        end
        7'b0000011: begin // load
          ram_addr = rs1_dat + I_imm12;
          is_ld = 1;
          case (funct3)
            3'b000: ram_re = 3'b101; // LB
            3'b001: ram_re = 3'b110; // LH
            3'b010: ram_re = 3'b111; // LW
            3'b100: ram_re = 3'b001; // LBU
            3'b101: ram_re = 3'b010; // LHU
          endcase
        end
        7'b0010111: begin regs_rd_wd = pc_ir + U_imm20; regs_rd_we = 1; end // AUIPC
        7'b1101111: begin regs_rd_wd = pc; regs_rd_we = 1; pc_nxt = pc_ir + J_imm20; bubble = 1; end // JAL
        7'b1100111: begin regs_rd_wd = pc; regs_rd_we = 1; pc_nxt = rs1_dat + I_imm12; bubble = 1; end // JALR
        7'b1100011: begin // branches
          case (funct3)
            3'b000: if (rs1_dat == rs2_dat) begin pc_nxt = pc_ir + B_imm12; bubble = 1; end // BEQ
            3'b001: if (rs1_dat != rs2_dat) begin pc_nxt = pc_ir + B_imm12; bubble = 1; end // BNE
            3'b100: if (rs1_dat < rs2_dat) begin pc_nxt = pc_ir + B_imm12; bubble = 1; end // BLT
            3'b101: if (rs1_dat >= rs2_dat) begin pc_nxt = pc_ir + B_imm12; bubble = 1; end // BGE
            3'b110: if ($unsigned(rs1_dat) < $unsigned(rs2_dat)) begin pc_nxt = pc_ir + B_imm12; bubble = 1; end // BLTU
            3'b111: if ($unsigned(rs1_dat) >= $unsigned(rs2_dat)) begin pc_nxt = pc_ir + B_imm12; bubble = 1; end // BGEU
          endcase
        end
      endcase
    end
  end

  always @(posedge clk) begin
    if (rst) begin
      pc <= 0;
      pc_ir <= 0;
      is_bubble <= 0;
      regs_we3 <= 0;
      ld_rd <= 0;
    end else begin
      regs_we3 <= is_ld;
      ld_rd <= rd;
      is_bubble <= bubble;
      pc <= pc_nxt;
      pc_ir <= pc_nxt - 4;
    end
  end

  Registers regs (
      .clk(clk), .rs1(rs1), .rs2(rs2), .rd(rd),
      .rd_wd(regs_rd_wd), .rd_we(regs_rd_we), .rd1(regs_rd1), .rd2(regs_rd2),
      .ra3(ld_rd), .wd3(ram_dout), .we3(regs_we3)
  );
endmodule

`default_nettype wire
