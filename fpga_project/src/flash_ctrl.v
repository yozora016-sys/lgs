`timescale 1ns/1ps

module flash_ctrl (
    input clk,
    input rst_n,
    
    input         req_read,
    input         req_write,
    input  [15:0] pw_in,
    output reg [15:0] pw_out,
    output reg    busy,
    output reg    read_done,
    output reg    write_done
);

    wire [31:0] flash_dout;
    reg flash_xe, flash_ye, flash_se, flash_prog, flash_erase, flash_nvstr;
    reg [8:0] flash_xadr;
    reg [5:0] flash_yadr;
    reg [31:0] flash_din;

    //ip core
    Gowin_User_Flash u_flash (
        .dout(flash_dout), 
        .xe(flash_xe), .ye(flash_ye), .se(flash_se), 
        .prog(flash_prog), .erase(flash_erase), .nvstr(flash_nvstr), 
        .xadr(flash_xadr), .yadr(flash_yadr), .din(flash_din)
    );

    //bo dem
    reg [24:0] delay_cnt;
    localparam T_5US   = 25'd135;       
    localparam T_40US  = 25'd1_080;     
    localparam T_40MS  = 25'd1_080_000; 

    localparam S_IDLE=0, S_READ=1, S_ERASE_1=2, S_ERASE_2=3, S_ERASE_3=4, S_PROG_1=5, S_PROG_2=6, S_PROG_3=7;
    reg [3:0] state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; busy <= 0; read_done <= 0; write_done <= 0;
            flash_xe <= 0; flash_ye <= 0; flash_se <= 0; 
            flash_prog <= 0; flash_erase <= 0; flash_nvstr <= 0;
            flash_xadr <= 0; flash_yadr <= 0; flash_din <= 0;
            delay_cnt <= 0; pw_out <= 16'hFFFF;
        end else begin
            read_done <= 0; write_done <= 0;

            case (state)
                S_IDLE: begin
                    flash_xe <= 0; 
                    flash_ye <= 0; 
                    flash_se <= 0; 
                    flash_prog <= 0;   
                    flash_erase <= 0; 
                    flash_nvstr <= 0;
                    if (req_read) begin 
                        busy <= 1; 
                        state <= S_READ; 
                        delay_cnt <= 0; 
                    end 
                    else if (req_write) begin 
                        busy <= 1; state <= S_ERASE_1; 
                        delay_cnt <= 0; 
                    end 
                    else busy <= 0;
                end

                S_READ: begin
                    flash_xadr <= 0; 
                    flash_yadr <= 0; 
                    flash_xe <= 1; 
                    flash_ye <= 1; 
                    flash_se <= 1; 
                    if (delay_cnt >= T_5US) begin 
                        pw_out <= flash_dout[15:0]; 
                        read_done <= 1; 
                        busy <= 0; 
                        state <= S_IDLE; 
                    end 
                    else delay_cnt <= delay_cnt + 1;
                end

                S_ERASE_1: begin 
                    flash_xadr <= 0; 
                    flash_xe <= 1; 
                    flash_erase <= 1;
                    if (delay_cnt >= T_5US) begin 
                        delay_cnt <= 0; 
                        state <= S_ERASE_2; 
                    end else 
                        delay_cnt <= delay_cnt + 1;
                end
                S_ERASE_2: begin 
                    flash_nvstr <= 1;
                    if (delay_cnt >= T_40MS) begin 
                        delay_cnt <= 0; 
                        state <= S_ERASE_3; 
                    end else 
                        delay_cnt <= delay_cnt + 1;
                end
                S_ERASE_3: begin 
                    flash_nvstr <= 0;
                    if (delay_cnt >= T_5US) begin 
                        flash_erase <= 0; 
                        flash_xe <= 0; 
                        delay_cnt <= 0; 
                        state <= S_PROG_1; 
                end else delay_cnt <= delay_cnt + 1;
                end

                S_PROG_1: begin
                    flash_xadr <= 0; 
                    flash_yadr <= 0; 
                    flash_din <= {16'h0000, pw_in};
                    flash_xe <= 1; 
                    flash_ye <= 1; 
                    flash_prog <= 1;
                    if (delay_cnt >= T_5US) begin 
                        delay_cnt <= 0; 
                        state <= S_PROG_2; 
                    end else delay_cnt <= delay_cnt + 1;
                end
                S_PROG_2: begin 
                    flash_nvstr <= 1;
                    if (delay_cnt >= T_40US) begin 
                        delay_cnt <= 0; 
                        state <= S_PROG_3; 
                    end else delay_cnt <= delay_cnt + 1;
                end
                S_PROG_3: begin 
                    flash_nvstr <= 0;
                    if (delay_cnt >= T_5US) begin 
                        flash_prog <= 0; 
                        flash_xe <= 0; 
                        flash_ye <= 0; 
                        write_done <= 1; 
                        busy <= 0; 
                        state <= S_IDLE; 
                    end 
                    else delay_cnt <= delay_cnt + 1;
                end
            endcase
        end
    end
endmodule