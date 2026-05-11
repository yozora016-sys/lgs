// ============================================================
// font_rom.v  –  5×8 ASCII Font ROM
// ============================================================
`timescale 1ns/1ps

module font_rom (
    input      [6:0] ascii,    // ASCII code
    input      [2:0] col,      // column 0-4
    output reg [7:0] data      // 8 pixel column data
);

    // We use synchronous-style combinational (case)
    // 5 columns per character, indexed by col[2:0]
    // ASCII range: 0x20 (Space) to 0x5A (Z), plus '*'=0x2A, '#'=0x23
    // digits '0'=0x30 .. '9'=0x39

    reg [39:0] char_data; // 5 bytes packed

    always @(*) begin
        case (ascii)
            // Space
            7'h20: char_data = 40'h00_00_00_00_00;
            // ! 
            7'h21: char_data = 40'h00_00_5F_00_00;
            // " 
            7'h22: char_data = 40'h00_07_00_07_00;
            // # 
            7'h23: char_data = 40'h14_7F_14_7F_14;
            // $ 
            7'h24: char_data = 40'h24_2A_7F_2A_12;
            // % 
            7'h25: char_data = 40'h23_13_08_64_62;
            // & 
            7'h26: char_data = 40'h36_49_55_22_50;
            // '
            7'h27: char_data = 40'h00_05_03_00_00;
            // (
            7'h28: char_data = 40'h00_1C_22_41_00;
            // )
            7'h29: char_data = 40'h00_41_22_1C_00;
            // *
            7'h2A: char_data = 40'h08_2A_1C_2A_08;
            // +
            7'h2B: char_data = 40'h08_08_3E_08_08;
            // ,
            7'h2C: char_data = 40'h00_50_30_00_00;
            // -
            7'h2D: char_data = 40'h08_08_08_08_08;
            // .
            7'h2E: char_data = 40'h00_60_60_00_00;
            // /
            7'h2F: char_data = 40'h20_10_08_04_02;
            // 0
            7'h30: char_data = 40'h3E_51_49_45_3E;
            // 1
            7'h31: char_data = 40'h00_42_7F_40_00;
            // 2
            7'h32: char_data = 40'h42_61_51_49_46;
            // 3
            7'h33: char_data = 40'h21_41_45_4B_31;
            // 4
            7'h34: char_data = 40'h18_14_12_7F_10;
            // 5
            7'h35: char_data = 40'h27_45_45_45_39;
            // 6
            7'h36: char_data = 40'h3C_4A_49_49_30;
            // 7
            7'h37: char_data = 40'h01_71_09_05_03;
            // 8
            7'h38: char_data = 40'h36_49_49_49_36;
            // 9
            7'h39: char_data = 40'h06_49_49_29_1E;
            // :
            7'h3A: char_data = 40'h00_36_36_00_00;
            // ;
            7'h3B: char_data = 40'h00_56_36_00_00;
            // =
            7'h3D: char_data = 40'h14_14_14_14_14;
            // ?
            7'h3F: char_data = 40'h02_01_51_09_06;
            // A
            7'h41: char_data = 40'h7E_11_11_11_7E;
            // B
            7'h42: char_data = 40'h7F_49_49_49_36;
            // C
            7'h43: char_data = 40'h3E_41_41_41_22;
            // D
            7'h44: char_data = 40'h7F_41_41_22_1C;
            // E
            7'h45: char_data = 40'h7F_49_49_49_41;
            // F
            7'h46: char_data = 40'h7F_09_09_09_01;
            // G
            7'h47: char_data = 40'h3E_41_49_49_7A;
            // H
            7'h48: char_data = 40'h7F_08_08_08_7F;
            // I
            7'h49: char_data = 40'h00_41_7F_41_00;
            // J
            7'h4A: char_data = 40'h20_40_41_3F_01;
            // K
            7'h4B: char_data = 40'h7F_08_14_22_41;
            // L
            7'h4C: char_data = 40'h7F_40_40_40_40;
            // M
            7'h4D: char_data = 40'h7F_02_04_02_7F;
            // N
            7'h4E: char_data = 40'h7F_04_08_10_7F;
            // O
            7'h4F: char_data = 40'h3E_41_41_41_3E;
            // P
            7'h50: char_data = 40'h7F_09_09_09_06;
            // Q
            7'h51: char_data = 40'h3E_41_51_21_5E;
            // R
            7'h52: char_data = 40'h7F_09_19_29_46;
            // S
            7'h53: char_data = 40'h46_49_49_49_31;
            // T
            7'h54: char_data = 40'h01_01_7F_01_01;
            // U
            7'h55: char_data = 40'h3F_40_40_40_3F;
            // V
            7'h56: char_data = 40'h1F_20_40_20_1F;
            // W
            7'h57: char_data = 40'h7F_20_18_20_7F;
            // X
            7'h58: char_data = 40'h63_14_08_14_63;
            // Y
            7'h59: char_data = 40'h03_04_78_04_03;
            // Z
            7'h5A: char_data = 40'h61_51_49_45_43;
            // underscore _
            7'h5F: char_data = 40'h40_40_40_40_40;
            default: char_data = 40'h00_00_00_00_00;
        endcase
    end

    always @(*) begin
        case (col)
            3'd0: data = char_data[39:32];
            3'd1: data = char_data[31:24];
            3'd2: data = char_data[23:16];
            3'd3: data = char_data[15:8];
            3'd4: data = char_data[7:0];
            default: data = 8'h00;
        endcase
    end

endmodule
