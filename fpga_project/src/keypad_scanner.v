`timescale 1ns / 1ps

module keypad_scanner(
    input clk,
    input rst_n,
    
    input  [3:0] row_in,  
    output reg [2:0] col_out, 
    
    output reg [3:0] key_val, 
    output reg       key_valid 
);

    reg [15:0] tick_cnt;
    wire tick_1ms = (tick_cnt == 16'd27_000);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) tick_cnt <= 0;
        else if (tick_1ms) tick_cnt <= 0;
        else tick_cnt <= tick_cnt + 1;
    end

    //fsm
    localparam S_SCAN             = 0; 
    localparam S_DEBOUNCE_PRESS   = 1;
    localparam S_WAIT_RELEASE     = 2; 
    localparam S_DEBOUNCE_RELEASE = 3;

    reg [1:0] state;
    reg [1:0] scan_col;
    reg [4:0] wait_cnt; 
    reg [3:0] saved_row;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_SCAN;
            scan_col <= 0;
            col_out <= 3'b110;
            key_valid <= 0;
            key_val <= 0;
            wait_cnt <= 0;
        end else begin
            key_valid <= 0; 
            
            //moi 1ms
            if (tick_1ms) begin
                case (state)
                    S_SCAN: begin
                        if (row_in != 4'b1111) begin
                            saved_row <= row_in;
                            wait_cnt <= 0;
                            state <= S_DEBOUNCE_PRESS;
                        end else begin
                            scan_col <= (scan_col == 2) ? 0 : scan_col + 1;
                            case (scan_col == 2 ? 0 : scan_col + 1)
                                0: col_out <= 3'b110; 
                                1: col_out <= 3'b101; 
                                2: col_out <= 3'b011; 
                            endcase
                        end
                    end

                    S_DEBOUNCE_PRESS: begin
                        if (row_in == saved_row) begin
                            wait_cnt <= wait_cnt + 1;
                            if (wait_cnt >= 20) begin             
                                key_valid <= 1; //bao da nhan nut

                                case (col_out)
                                    3'b110: case (saved_row) // c1
                                        4'b1110: key_val <= 4'h1;
                                        4'b1101: key_val <= 4'h4;
                                        4'b1011: key_val <= 4'h7;
                                        4'b0111: key_val <= 4'hE; // *
                                    endcase
                                    3'b101: case (saved_row) //c2
                                        4'b1110: key_val <= 4'h2;
                                        4'b1101: key_val <= 4'h5;
                                        4'b1011: key_val <= 4'h8;
                                        4'b0111: key_val <= 4'h0;
                                    endcase
                                    3'b011: case (saved_row) //c3
                                        4'b1110: key_val <= 4'h3;
                                        4'b1101: key_val <= 4'h6;
                                        4'b1011: key_val <= 4'h9;
                                        4'b0111: key_val <= 4'hF;
                                    endcase
                                endcase
                                
                                
                                state <= S_WAIT_RELEASE; 
                            end
                        end else begin
                            state <= S_SCAN;
                        end
                    end

                    S_WAIT_RELEASE: begin
                        if (row_in == 4'b1111) begin
                            wait_cnt <= 0;
                            state <= S_DEBOUNCE_RELEASE;
                        end
                    end

                    S_DEBOUNCE_RELEASE: begin
                        if (row_in == 4'b1111) begin
                            wait_cnt <= wait_cnt + 1;
                            if (wait_cnt >= 20) begin 
                                state <= S_SCAN; 
                            end
                        end else begin
                            state <= S_WAIT_RELEASE;
                        end
                    end
                endcase
            end
        end
    end
endmodule