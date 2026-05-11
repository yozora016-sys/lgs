`timescale 1ns/1ps

module oled_ctrl #(
    parameter OLED_ADDR= 7'h3C
)(
    input        clk,
    input        rst_n,

    // Text interface (Each line now contains only 8 characters due to x2 scaled text)
    input [63:0] line0, // 8 characters x 8 bits = 64 bits
    input [63:0] line1,
    input [63:0] line2,
    input [63:0] line3,

    input        refresh,
    output reg   busy,
    input        bus_grant,

    // I2C Master interface
    output reg       i2c_en,
    output reg       i2c_cmd_start,
    output reg       i2c_cmd_stop,
    output reg       i2c_rw,
    output reg [7:0] i2c_data_wr,
    output reg       i2c_send_ack,
    input            i2c_busy_in
);

    // =========================================================
    // OLED Initialization (Page Addressing Mode)
    // =========================================================
    localparam INIT_LEN = 25;
    reg [7:0] init_rom [0:INIT_LEN-1];
    initial begin
        init_rom[0]=8'hAE; init_rom[1]=8'hD5; init_rom[2]=8'h80; init_rom[3]=8'hA8;
        init_rom[4]=8'h3F; init_rom[5]=8'hD3; init_rom[6]=8'h00; init_rom[7]=8'h40;
        init_rom[8]=8'h8D; init_rom[9]=8'h14; init_rom[10]=8'h20; init_rom[11]=8'h02; // Page Addressing
        init_rom[12]=8'hA1; init_rom[13]=8'hC8; init_rom[14]=8'hDA; init_rom[15]=8'h12;
        init_rom[16]=8'h81; init_rom[17]=8'hCF; init_rom[18]=8'hD9; init_rom[19]=8'hF1;
        init_rom[20]=8'hDB; init_rom[21]=8'h40; init_rom[22]=8'hA4; init_rom[23]=8'hA6;
        init_rom[24]=8'hAF; // Display ON
    end

    // =========================================================
    // FSM States
    // =========================================================
    localparam [4:0] S_IDLE=0, S_INIT_START=1, S_INIT_CTRL=2, S_INIT_LOOP=3, S_WAIT_INIT=4;
    localparam [4:0] S_PAGE_START=5, S_PAGE_CMD0=6, S_DRAW_CTRL=7, S_DRAW_CHAR=8, S_WAIT=9;
    
    reg [4:0] state, return_state;
    reg prev_i2c_busy;
    wire i2c_fall = prev_i2c_busy & ~i2c_busy_in;

    reg [4:0] init_idx;
    reg [2:0] page;        // OLED has 8 pages (0->7). X2 text will occupy 2 pages/line
    reg [2:0] char_idx;    // 0 to 7 (8 characters)
    reg [3:0] col_idx;     // 0 to 9 (5-column Font -> Scaled to 10 columns)
    reg [1:0] phase;

    // =========================================================
    // Font Extraction and x2 Scaling Logic
    // =========================================================
    reg [6:0] cur_ascii;
    reg [63:0] cur_line;
    
    // 1. Select the current text line to print (Each text line actually occupies 2 OLED pages)
    always @(*) begin
        case (page[2:1]) // page 0,1 -> line0; page 2,3 -> line1 ...
            2'd0: cur_line = line0;
            2'd1: cur_line = line1;
            2'd2: cur_line = line2;
            2'd3: cur_line = line3;
            default: cur_line = line0;
        endcase
    end

    // 2. Get ASCII code
    always @(*) cur_ascii = cur_line[62 - char_idx*8 -: 7];

    // 3. Read original Font column (col_idx divided by 2 to get the correct original column: 0,1->0; 2,3->1...)
    wire [7:0] font_col_raw;
    font_rom u_font (
        .ascii (cur_ascii),
        .col   (col_idx[3:1]), 
        .data  (font_col_raw)
    );

    // 4. Vertical x2 Scale (Convert 1 8-bit byte into 2 16-bit bytes)
    // Example: 0101 -> 00110011
    wire [15:0] font_col_scaled = {
        font_col_raw[7], font_col_raw[7], font_col_raw[6], font_col_raw[6],
        font_col_raw[5], font_col_raw[5], font_col_raw[4], font_col_raw[4],
        font_col_raw[3], font_col_raw[3], font_col_raw[2], font_col_raw[2],
        font_col_raw[1], font_col_raw[1], font_col_raw[0], font_col_raw[0]
    };

    // 5. Select upper or lower half depending on even or odd Page
    wire [7:0] final_data_to_send = (page[0] == 0) ? font_col_scaled[7:0] : font_col_scaled[15:8];

    // =========================================================
    // Main State Machine
    // =========================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; busy <= 0; i2c_en <= 0; i2c_send_ack <= 0;
            init_idx <= 0; page <= 0; char_idx <= 0; col_idx <= 0; phase <= 0;
        end else begin
            prev_i2c_busy <= i2c_busy_in;
            i2c_en <= 0; i2c_send_ack <= 0;

            case (state)
                S_IDLE: begin
                    busy <= 0;
                    if (refresh) begin
                        busy <= 1; init_idx <= 0; state <= S_INIT_START;
                    end
                end

                S_INIT_START: if (bus_grant && !i2c_busy_in) begin
                    i2c_en<=1; i2c_cmd_start<=1; i2c_cmd_stop<=0; i2c_rw<=0; i2c_data_wr<={OLED_ADDR,1'b0};
                    return_state<=S_INIT_CTRL; state<=S_WAIT;
                end
                S_INIT_CTRL: if (bus_grant && !i2c_busy_in) begin
                    i2c_en<=1; i2c_cmd_start<=0; i2c_cmd_stop<=0; i2c_rw<=0; i2c_data_wr<=8'h00;
                    return_state<=S_INIT_LOOP; state<=S_WAIT;
                end
                S_INIT_LOOP: if (bus_grant && !i2c_busy_in) begin
                    i2c_en<=1; i2c_cmd_start<=0; i2c_cmd_stop<=(init_idx==INIT_LEN-1); i2c_rw<=0; i2c_data_wr<=init_rom[init_idx];
                    init_idx<=init_idx+1; return_state<=(init_idx==INIT_LEN-1)?S_WAIT_INIT:S_INIT_LOOP; state<=S_WAIT;
                end
                S_WAIT_INIT: begin
                    page <= 0; char_idx <= 0; col_idx <= 0; phase <= 0; state <= S_PAGE_START;
                end

                S_PAGE_START: case (phase)
                    0: if(bus_grant && !i2c_busy_in) begin i2c_en<=1; i2c_cmd_start<=1; i2c_cmd_stop<=0; i2c_data_wr<={OLED_ADDR,1'b0}; return_state<=S_PAGE_START; phase<=1; state<=S_WAIT; end
                    1: if(bus_grant && !i2c_busy_in) begin i2c_en<=1; i2c_cmd_start<=0; i2c_cmd_stop<=0; i2c_data_wr<=8'h00; return_state<=S_PAGE_START; phase<=2; state<=S_WAIT; end
                    2: if(bus_grant && !i2c_busy_in) begin i2c_en<=1; i2c_cmd_start<=0; i2c_cmd_stop<=0; i2c_data_wr<=8'hB0 | page; return_state<=S_PAGE_START; phase<=3; state<=S_WAIT; end
                    3: if(bus_grant && !i2c_busy_in) begin i2c_en<=1; i2c_cmd_start<=0; i2c_cmd_stop<=0; i2c_data_wr<=8'h00; return_state<=S_PAGE_CMD0; phase<=0; state<=S_WAIT; end
                endcase
                S_PAGE_CMD0: if (bus_grant && !i2c_busy_in) begin
                    i2c_en<=1; i2c_cmd_start<=0; i2c_cmd_stop<=1; i2c_data_wr<=8'h10;
                    return_state<=S_DRAW_CTRL; phase<=0; state<=S_WAIT;
                end

                S_DRAW_CTRL: case (phase)
                    0: if(bus_grant && !i2c_busy_in) begin i2c_en<=1; i2c_cmd_start<=1; i2c_cmd_stop<=0; i2c_data_wr<={OLED_ADDR,1'b0}; return_state<=S_DRAW_CTRL; phase<=1; state<=S_WAIT; end
                    1: if(bus_grant && !i2c_busy_in) begin i2c_en<=1; i2c_cmd_start<=0; i2c_cmd_stop<=0; i2c_data_wr<=8'h40; return_state<=S_DRAW_CHAR; phase<=0; char_idx<=0; col_idx<=0; state<=S_WAIT; end
                endcase

                S_DRAW_CHAR: if (bus_grant && !i2c_busy_in) begin
                    i2c_en <= 1; i2c_cmd_start <= 0; i2c_rw <= 0;
                    
                    // Draw Scaled Font or Empty Column (Gap)
                    if (col_idx < 10) i2c_data_wr <= final_data_to_send;
                    else i2c_data_wr <= 8'h00; // 6-column gap = 16 total columns per character

                    // Handle column, character, and page transitions
                    if (col_idx < 15) begin
                        col_idx <= col_idx + 1; i2c_cmd_stop <= 0; return_state <= S_DRAW_CHAR;
                    end else begin
                        col_idx <= 0;
                        if (char_idx < 7) begin
                            char_idx <= char_idx + 1; i2c_cmd_stop <= 0; return_state <= S_DRAW_CHAR;
                        end else begin
                            char_idx <= 0; i2c_cmd_stop <= 1; // STOP after finishing the line
                            if (page < 7) begin page <= page + 1; return_state <= S_PAGE_START; end
                            else begin page <= 0; return_state <= S_IDLE; end // Finished full screen
                        end
                    end
                    state <= S_WAIT;
                end

                S_WAIT: if (i2c_fall) begin state <= return_state; if (return_state == S_IDLE) busy <= 0; end
            endcase
        end
    end
endmodule