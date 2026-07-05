`include "ctrl_encode_def.v"

module ctrl(Op, Funct7, Funct3, Zero, 
            RegWrite, MemWrite, MemRead,
            EXTOp, ALUOp, NPCOp, 
            ALUSrc, WDSel
            );
            
   input  [6:0] Op;
   input  [6:0] Funct7;
   input  [2:0] Funct3;
   input        Zero;
   
   output       RegWrite;
   output       MemWrite;
   output       MemRead;
   output [5:0] EXTOp;
   output [4:0] ALUOp;
   output [4:0] NPCOp;
   output       ALUSrc;
   output [1:0] WDSel;
   
   // ---------- 指令类型解码 ----------
   wire LUI    = (Op == 7'b0110111);
   wire AUIPC  = (Op == 7'b0010111);
   wire rtype  = (Op == 7'b0110011);
   wire itype  = (Op == 7'b0010011);
   wire load   = (Op == 7'b0000011);
   wire store  = (Op == 7'b0100011);
   wire branch = (Op == 7'b1100011);
   wire jal    = (Op == 7'b1101111);
   wire jalr   = (Op == 7'b1100111);

   // ---------- R-type 子类型 ----------
   wire i_add  = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b000);
   wire i_sub  = rtype && (Funct7 == 7'b0100000) && (Funct3 == 3'b000);
   wire i_sll  = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b001);
   wire i_slt  = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b010);
   wire i_sltu = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b011);
   wire i_xor  = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b100);
   wire i_srl  = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b101);
   wire i_sra  = rtype && (Funct7 == 7'b0100000) && (Funct3 == 3'b101);
   wire i_or   = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b110);
   wire i_and  = rtype && (Funct7 == 7'b0000000) && (Funct3 == 3'b111);

   // ---------- I-type 子类型 ----------
   wire i_addi = itype && (Funct3 == 3'b000);
   wire i_slti = itype && (Funct3 == 3'b010);
   wire i_sltiu= itype && (Funct3 == 3'b011);
   wire i_xori = itype && (Funct3 == 3'b100);
   wire i_ori  = itype && (Funct3 == 3'b110);
   wire i_andi = itype && (Funct3 == 3'b111);
   wire i_slli = itype && (Funct3 == 3'b001) && (Funct7 == 7'b0000000);
   wire i_srli = itype && (Funct3 == 3'b101) && (Funct7 == 7'b0000000);
   wire i_srai = itype && (Funct3 == 3'b101) && (Funct7 == 7'b0100000);

   // ---------- 分支子类型 ----------
   wire beq  = branch && (Funct3 == 3'b000);
   wire bne  = branch && (Funct3 == 3'b001);
   wire blt  = branch && (Funct3 == 3'b100);
   wire bge  = branch && (Funct3 == 3'b101);
   wire bltu = branch && (Funct3 == 3'b110);
   wire bgeu = branch && (Funct3 == 3'b111);

   // ---------- 控制信号生成 ----------
   assign RegWrite = rtype | itype | load | LUI | AUIPC | jal | jalr;
   assign MemWrite = store;
   assign MemRead  = load;
   assign ALUSrc   = itype | load | store | LUI | AUIPC;

   // ---------- EXT 操作码 ----------
   assign EXTOp[5] = 0;
   assign EXTOp[4] = (itype || load || jalr) ? 1'b1 : 1'b0;  // I-type
   assign EXTOp[3] = store;                                   // S-type
   assign EXTOp[2] = branch;                                  // B-type
   assign EXTOp[1] = LUI || AUIPC;                            // U-type
   assign EXTOp[0] = jal;                                     // J-type

   // ---------- WDSel ----------
   assign WDSel[1] = (jal || jalr) ? 1'b1 : 1'b0;
   assign WDSel[0] = load ? 1'b1 : 1'b0;

   // ---------- NPCOp ----------
   assign NPCOp[4] = 0;
   assign NPCOp[3] = 0;
   assign NPCOp[2] = (jal || jalr) ? 1'b1 : 1'b0;
   assign NPCOp[1] = branch ? 1'b1 : 1'b0;
   assign NPCOp[0] = (jal || jalr) ? 1'b1 : 1'b0;   // 用于区分 jal 和 jalr

   // ---------- ALUOp ----------
   wire [4:0] aluop_r = i_add  ? `ALUOp_add :
                        i_sub  ? `ALUOp_sub :
                        i_sll  ? `ALUOp_sll :
                        i_slt  ? `ALUOp_slt :
                        i_sltu ? `ALUOp_sltu :
                        i_xor  ? `ALUOp_xor :
                        i_srl  ? `ALUOp_srl :
                        i_sra  ? `ALUOp_sra :
                        i_or   ? `ALUOp_or :
                        i_and  ? `ALUOp_and :
                        `ALUOp_nop;

   wire [4:0] aluop_i = i_addi ? `ALUOp_add :
                        i_slti ? `ALUOp_slt :
                        i_sltiu? `ALUOp_sltu :
                        i_xori ? `ALUOp_xor :
                        i_ori  ? `ALUOp_or :
                        i_andi ? `ALUOp_and :
                        i_slli ? `ALUOp_sll :
                        i_srli ? `ALUOp_srl :
                        i_srai ? `ALUOp_sra :
                        `ALUOp_nop;

   wire [4:0] aluop_b = beq  ? `ALUOp_sub :
                        bne  ? `ALUOp_bne :
                        blt  ? `ALUOp_blt :
                        bge  ? `ALUOp_bge :
                        bltu ? `ALUOp_bltu :
                        bgeu ? `ALUOp_bgeu :
                        `ALUOp_nop;

   assign ALUOp = rtype ? aluop_r :
                  itype ? aluop_i :
                  branch? aluop_b :
                  (LUI || AUIPC) ? `ALUOp_lui :
                  (load || store || jal || jalr) ? `ALUOp_add :
                  `ALUOp_nop;

endmodule