`include "ctrl_encode_def.v"

module SCCPU(
    input         clk,
    input         reset,
    input  [31:0] inst_in,
    input  [31:0] Data_in,
    output        mem_w,
    output [31:0] PC_out,
    output [31:0] Addr_out,
    output [31:0] Data_out,
    input  [4:0]  reg_sel,
    output [31:0] reg_data
);

    // ---------- 流水线寄存器 ----------
    reg [31:0] IF_ID_inst, IF_ID_PC, IF_ID_PC4;
    reg [31:0] ID_EX_PC, ID_EX_PC4, ID_EX_Imm, ID_EX_rs1_data, ID_EX_rs2_data;
    reg [4:0]  ID_EX_rs1_addr, ID_EX_rs2_addr, ID_EX_rd;
    reg        ID_EX_RegWrite, ID_EX_MemWrite, ID_EX_ALUSrc;
    reg [1:0]  ID_EX_WDSel;
    reg [4:0]  ID_EX_ALUOp;
    reg [2:0]  ID_EX_NPCOp;
    reg [31:0] EX_MEM_ALUout, EX_MEM_rs2_data, EX_MEM_PC4;
    reg [4:0]  EX_MEM_rd;
    reg        EX_MEM_RegWrite, EX_MEM_MemWrite;
    reg [1:0]  EX_MEM_WDSel;
    reg [31:0] MEM_WB_ALUout, MEM_WB_DMout, MEM_WB_PC4;
    reg [4:0]  MEM_WB_rd;
    reg        MEM_WB_RegWrite;
    reg [1:0]  MEM_WB_WDSel;

    reg [31:0] PC;
    wire [31:0] next_PC;
    
    // ---------- 控制信号（直接生成，不使用 hazard 模块） ----------
    wire PCWrite, IF_ID_Write, ID_EX_Flush, IF_ID_Clear;
    // 始终允许流水线推进，不清除任何寄存器（分支跳转时 PC 会变化，但指令流不会冲刷）
    assign PCWrite      = 1'b1;
    assign IF_ID_Write  = 1'b1;
    assign ID_EX_Flush  = 1'b0;
    assign IF_ID_Clear  = 1'b0;

    // ---------- 组合逻辑信号（从 IF/ID 阶段提取） ----------
    wire [6:0] Op     = IF_ID_inst[6:0];
    wire [6:0] Funct7 = IF_ID_inst[31:25];
    wire [2:0] Funct3 = IF_ID_inst[14:12];
    wire [4:0] rs1    = IF_ID_inst[19:15];
    wire [4:0] rs2    = IF_ID_inst[24:20];
    wire [4:0] rd     = IF_ID_inst[11:7];

    // ---------- 控制、立即数扩展、寄存器文件 ----------
    wire        RegWrite, MemWrite, ALUSrc;
    wire [5:0]  EXTOp;
    wire [4:0]  ALUOp;
    wire [2:0]  NPCOp;
    wire [1:0]  WDSel;
    wire [31:0] Imm32;
    wire [31:0] RD1, RD2;
    wire [31:0] aluout;
    wire        Zero;

    ctrl U_ctrl(
        .Op(Op), .Funct7(Funct7), .Funct3(Funct3), .Zero(1'b0),
        .RegWrite(RegWrite), .MemWrite(MemWrite),
        .EXTOp(EXTOp), .ALUOp(ALUOp), .NPCOp(NPCOp),
        .ALUSrc(ALUSrc), .WDSel(WDSel)
    );

    EXT U_EXT(
        .iimm(IF_ID_inst[31:20]),
        .simm({IF_ID_inst[31:25], IF_ID_inst[11:7]}),
        .bimm({IF_ID_inst[31], IF_ID_inst[7], IF_ID_inst[30:25], IF_ID_inst[11:8]}),
        .uimm(IF_ID_inst[31:12]),
        .jimm({IF_ID_inst[31], IF_ID_inst[19:12], IF_ID_inst[20], IF_ID_inst[30:21]}),
        .EXTOp(EXTOp), .immout(Imm32)
    );

    wire [31:0] MEM_WB_WD;
    RF U_RF(
        .clk(clk), .rst(reset),
        .RFWr(MEM_WB_RegWrite),
        .A1(rs1), .A2(rs2), .A3(MEM_WB_rd),
        .WD(MEM_WB_WD),
        .RD1(RD1), .RD2(RD2),
        .reg_sel(reg_sel),
        .reg_data(reg_data)
    );

    // ---------- 转发逻辑（不依赖 hazard 模块） ----------
    wire [31:0] EX_MEM_ForwardData = EX_MEM_ALUout;
    wire [31:0] MEM_WB_ForwardData = MEM_WB_WD;

    wire forward_rs1_from_ex = (EX_MEM_RegWrite && (EX_MEM_rd != 5'b0) && (EX_MEM_rd == ID_EX_rs1_addr));
    wire forward_rs1_from_mem = (MEM_WB_RegWrite && (MEM_WB_rd != 5'b0) && (MEM_WB_rd == ID_EX_rs1_addr));
    wire forward_rs2_from_ex = (EX_MEM_RegWrite && (EX_MEM_rd != 5'b0) && (EX_MEM_rd == ID_EX_rs2_addr));
    wire forward_rs2_from_mem = (MEM_WB_RegWrite && (MEM_WB_rd != 5'b0) && (MEM_WB_rd == ID_EX_rs2_addr));

    wire [31:0] forward_rs1_data = forward_rs1_from_ex ? EX_MEM_ForwardData :
                                   forward_rs1_from_mem ? MEM_WB_ForwardData :
                                   ID_EX_rs1_data;
    wire [31:0] forward_rs2_data = forward_rs2_from_ex ? EX_MEM_ForwardData :
                                   forward_rs2_from_mem ? MEM_WB_ForwardData :
                                   ID_EX_rs2_data;

    // ---------- EX 阶段 ----------
    wire [31:0] A = forward_rs1_data;
    wire [31:0] B = ID_EX_ALUSrc ? ID_EX_Imm : forward_rs2_data;

    alu U_alu(.A(A), .B(B), .ALUOp(ID_EX_ALUOp), .C(aluout), .Zero(Zero));

    // ---------- 分支/跳转判断（组合逻辑） ----------
    wire [31:0] branch_target;
    assign branch_target = (ID_EX_NPCOp == `NPC_JALR) ? ((A + ID_EX_Imm) & 32'hfffffffe) :
                           ID_EX_PC + ID_EX_Imm;

    wire branch_taken = (ID_EX_NPCOp == `NPC_JUMP || ID_EX_NPCOp == `NPC_JALR) ? 1'b1 :
                        (ID_EX_NPCOp == `NPC_BRANCH) ? Zero :
                        1'b0;

    // ---------- PC 更新 ----------
    assign next_PC = branch_taken ? branch_target : PC + 4;
    always @(posedge clk or posedge reset) begin
        if (reset) PC <= 32'h0;
        else if (PCWrite) PC <= next_PC;
    end

    // ---------- IF/ID 寄存器 ----------
    always @(posedge clk or posedge reset) begin
        if (reset || IF_ID_Clear) begin
            IF_ID_inst <= 32'b0;
            IF_ID_PC   <= 32'b0;
            IF_ID_PC4  <= 32'b0;
        end else if (IF_ID_Write) begin
            IF_ID_inst <= inst_in;
            IF_ID_PC   <= PC;
            IF_ID_PC4  <= PC + 4;
        end
    end

    // ---------- ID/EX 寄存器 ----------
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            // 复位清零所有
            ID_EX_PC        <= 32'b0;
            ID_EX_PC4       <= 32'b0;
            ID_EX_Imm       <= 32'b0;
            ID_EX_rs1_data  <= 32'b0;
            ID_EX_rs2_data  <= 32'b0;
            ID_EX_rs1_addr  <= 5'b0;
            ID_EX_rs2_addr  <= 5'b0;
            ID_EX_rd        <= 5'b0;
            ID_EX_RegWrite  <= 1'b0;
            ID_EX_MemWrite  <= 1'b0;
            ID_EX_ALUSrc    <= 1'b0;
            ID_EX_WDSel     <= 2'b0;
            ID_EX_ALUOp     <= 5'b0;
            ID_EX_NPCOp     <= 3'b0;
        end else begin
            // 冲刷时只清空数据和控制，保留地址（因为 ID_EX_Flush 恒为 0，此分支不会执行）
            if (ID_EX_Flush) begin
                ID_EX_PC        <= 32'b0;
                ID_EX_PC4       <= 32'b0;
                ID_EX_Imm       <= 32'b0;
                ID_EX_rs1_data  <= 32'b0;
                ID_EX_rs2_data  <= 32'b0;
                // 地址不清零
                // ID_EX_rs1_addr  <= 5'b0;
                // ID_EX_rs2_addr  <= 5'b0;
                // ID_EX_rd        <= 5'b0;
                ID_EX_RegWrite  <= 1'b0;
                ID_EX_MemWrite  <= 1'b0;
                ID_EX_ALUSrc    <= 1'b0;
                ID_EX_WDSel     <= 2'b0;
                ID_EX_ALUOp     <= 5'b0;
                ID_EX_NPCOp     <= 3'b0;
            end else begin
                // 正常更新
                ID_EX_PC        <= IF_ID_PC;
                ID_EX_PC4       <= IF_ID_PC4;
                ID_EX_Imm       <= Imm32;
                ID_EX_rs1_data  <= RD1;
                ID_EX_rs2_data  <= RD2;
                ID_EX_rs1_addr  <= rs1;
                ID_EX_rs2_addr  <= rs2;
                ID_EX_rd        <= rd;
                ID_EX_RegWrite  <= RegWrite;
                ID_EX_MemWrite  <= MemWrite;
                ID_EX_ALUSrc    <= ALUSrc;
                ID_EX_WDSel     <= WDSel;
                ID_EX_ALUOp     <= ALUOp;
                ID_EX_NPCOp     <= NPCOp;
            end
        end
    end

    // ---------- EX/MEM 寄存器 ----------
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            EX_MEM_ALUout   <= 32'b0;
            EX_MEM_rs2_data <= 32'b0;
            EX_MEM_PC4      <= 32'b0;
            EX_MEM_rd       <= 5'b0;
            EX_MEM_RegWrite <= 1'b0;
            EX_MEM_MemWrite <= 1'b0;
            EX_MEM_WDSel    <= 2'b0;
        end else begin
            EX_MEM_ALUout   <= aluout;
            EX_MEM_rs2_data <= forward_rs2_data;
            EX_MEM_PC4      <= ID_EX_PC4;
            EX_MEM_rd       <= ID_EX_rd;
            EX_MEM_RegWrite <= ID_EX_RegWrite;
            EX_MEM_MemWrite <= ID_EX_MemWrite;
            EX_MEM_WDSel    <= ID_EX_WDSel;
        end
    end

    // ---------- MEM/WB 寄存器 ----------
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            MEM_WB_ALUout   <= 32'b0;
            MEM_WB_DMout    <= 32'b0;
            MEM_WB_PC4      <= 32'b0;
            MEM_WB_rd       <= 5'b0;
            MEM_WB_RegWrite <= 1'b0;
            MEM_WB_WDSel    <= 2'b0;
        end else begin
            MEM_WB_ALUout   <= EX_MEM_ALUout;
            MEM_WB_DMout    <= Data_in;
            MEM_WB_PC4      <= EX_MEM_PC4;
            MEM_WB_rd       <= EX_MEM_rd;
            MEM_WB_RegWrite <= EX_MEM_RegWrite;
            MEM_WB_WDSel    <= EX_MEM_WDSel;
        end
    end

    // ---------- 写回数据选择 ----------
    assign MEM_WB_WD = (MEM_WB_WDSel == `WDSel_FromALU) ? MEM_WB_ALUout :
                       (MEM_WB_WDSel == `WDSel_FromMEM) ? MEM_WB_DMout :
                       (MEM_WB_WDSel == `WDSel_FromPC)  ? MEM_WB_PC4 :
                       32'b0;

    // ---------- 输出 ----------
    assign PC_out   = PC;
    assign Addr_out = EX_MEM_ALUout;
    assign Data_out = EX_MEM_rs2_data;
    assign mem_w    = EX_MEM_MemWrite;

endmodule