`include "ctrl_encode_def.v"

module hazard (
    input  [4:0] IF_ID_rs1,
    input  [4:0] IF_ID_rs2,
    input  [4:0] ID_EX_rs1_addr,
    input  [4:0] ID_EX_rs2_addr,
    input  [4:0] ID_EX_rd,
    input        ID_EX_RegWrite,
    input  [4:0] EX_MEM_rd,
    input        EX_MEM_RegWrite,
    input  [4:0] MEM_WB_rd,
    input        MEM_WB_RegWrite,
    input        branch_taken,
    output reg [1:0] ForwardA,
    output reg [1:0] ForwardB,
    output reg       PCWrite,
    output reg       IF_ID_Write,
    output reg       ID_EX_Flush,
    output reg       IF_ID_Clear
);

    always @(*) begin
        ForwardA     = 2'b00;
        ForwardB     = 2'b00;
        PCWrite      = 1'b1;
        IF_ID_Write  = 1'b1;
        ID_EX_Flush  = 1'b0;
        IF_ID_Clear  = 1'b0;

        // ---------- 数据转发 ----------
        if (EX_MEM_RegWrite && (EX_MEM_rd != 5'b0)) begin
            if (EX_MEM_rd == ID_EX_rs1_addr) ForwardA = 2'b10;
            if (EX_MEM_rd == ID_EX_rs2_addr) ForwardB = 2'b10;
        end
        if (MEM_WB_RegWrite && (MEM_WB_rd != 5'b0)) begin
            if (ForwardA == 2'b00 && MEM_WB_rd == ID_EX_rs1_addr) ForwardA = 2'b01;
            if (ForwardB == 2'b00 && MEM_WB_rd == ID_EX_rs2_addr) ForwardB = 2'b01;
        end

        // ---------- 数据冒险：加载使用（Load-Use）暂停 ----------
        if (ID_EX_RegWrite && (ID_EX_rd != 5'b0) &&
            (ID_EX_rd == IF_ID_rs1 || ID_EX_rd == IF_ID_rs2)) begin
            PCWrite     = 1'b0;
            IF_ID_Write = 1'b0;
            ID_EX_Flush = 1'b1;
        end

        // 额外的安全检查
        if (EX_MEM_RegWrite && (EX_MEM_rd != 5'b0) &&
            (EX_MEM_rd == IF_ID_rs1 || EX_MEM_rd == IF_ID_rs2)) begin
            PCWrite     = 1'b0;
            IF_ID_Write = 1'b0;
            ID_EX_Flush = 1'b1;
        end
        if (MEM_WB_RegWrite && (MEM_WB_rd != 5'b0) &&
            (MEM_WB_rd == IF_ID_rs1 || MEM_WB_rd == IF_ID_rs2)) begin
            PCWrite     = 1'b0;
            IF_ID_Write = 1'b0;
            ID_EX_Flush = 1'b1;
        end

        // ---------- 分支/跳转冲刷 ----------
        // 暂时完全禁用冲刷，以免影响后续指令
        // if (branch_taken) begin
        //     PCWrite     = 1'b1;
        //     IF_ID_Write = 1'b0;
        //     ID_EX_Flush = 1'b1;
        //     IF_ID_Clear = 1'b1;
        // end
    end
endmodule