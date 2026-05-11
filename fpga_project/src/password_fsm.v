`timescale 1ns/1ps

module password_fsm (
    input clk, rst_n,
    input [3:0] key_val, input key_valid, 
    output reg [2:0] state, 
    output reg [3:0] digit0, digit1, digit2, digit3, 
    output reg [2:0] count,
    
    //flash
    output reg req_flash_read,
    output reg req_flash_write,
    output wire [15:0] flash_data_out,
    input  [15:0] flash_data_in,
    input  flash_read_done,
    input  flash_write_done
);

    localparam S_INPUT=3'd0, S_OPEN=3'd1, S_WRONG=3'd2, S_SETPW=3'd3, S_SET_OK=3'd4;
    localparam S_BOOT=3'd5, S_SAVING=3'd6; 

    reg [25:0] auto_lock_timer;//bao ghi vao flash hay ko
    localparam TWO_SECONDS = 26'd54_000_000;
    reg [3:0] pw0, pw1, pw2, pw3;

    assign flash_data_out = {pw0, pw1, pw2, pw3};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_BOOT; 
            count <= 0; 
            auto_lock_timer <= 0;
            req_flash_read <= 0;    
            req_flash_write <= 0;
            pw0<=1; pw1<=2; pw2<=3; pw3<=4;
        end else begin
            req_flash_read <= 0; 
            req_flash_write <= 0; 
            //start
            if (state == S_BOOT) begin 
                //neu...ghi flash
                if (auto_lock_timer == 0) begin 
                    req_flash_read <= 1; 
                    auto_lock_timer <= 1; 
                end
                //ghi xong
                if (flash_read_done) begin
                    if (flash_data_in != 16'hFFFF) begin 
                        //nap lai mk cu
                        pw0 <= flash_data_in[15:12]; 
                        pw1 <= flash_data_in[11:8];
                        pw2 <= flash_data_in[7:4];   
                        pw3 <= flash_data_in[3:0];
                    end
                    // chuyen state
                    state <= S_INPUT; 
                    auto_lock_timer <= 0;
                end
            end
            //save
            else if (state == S_SAVING) begin 
                
                if (auto_lock_timer == 0) begin 
                    req_flash_write <= 1; 
                    auto_lock_timer <= 1; 
                end
                if (flash_write_done) begin
                    state <= S_SET_OK; 
                    auto_lock_timer <= 0; 
                end
            end
            
            else begin 
                if (state == S_OPEN || state == S_SET_OK || state == S_WRONG) begin
                    //neu qua 2s ve lai input
                    if (auto_lock_timer >= TWO_SECONDS) begin
                        state <= S_INPUT; 
                        count <= 0; 
                        auto_lock_timer <= 0;
                    //dem len 2s
                    end else auto_lock_timer <= auto_lock_timer + 1;
                end else auto_lock_timer <= 0;
                //neu bam phim *
                if (key_valid) begin
                    if (key_val == 4'hE) begin 
                        state <= S_SETPW; 
                        count <= 0; 
                    end 
                    //neu bam #
                    else if (key_val == 4'hF) begin
                        if (state == S_SETPW) begin
                            if (count == 4) begin 
                                pw0 <= digit0; 
                                pw1 <= digit1; 
                                pw2 <= digit2; 
                                pw3 <= digit3;
                                state <= S_SAVING; 
                            end else state <= S_INPUT;
                            count <= 0;       
                        end 
                        //input
                        else if (state == S_INPUT) begin
                            //neu du 4 so
                            if (count == 4 && digit0==pw0 && digit1==pw1 && digit2==pw2 && digit3==pw3)state <= S_OPEN; 
                            else state <= S_WRONG;
                            count <= 0;       
                        end else begin 
                                    state <= S_INPUT; count <= 0; 
                                end
                    end 
                    //input+set pass
                    else if ((state == S_INPUT || state == S_SETPW) && count < 4 && key_val <= 4'h9) begin
                        if (count==0) digit0<=key_val; 
                        if (count==1) digit1<=key_val;
                        if (count==2) digit2<=key_val; 
                        if (count==3) digit3<=key_val;
                        count <= count + 1;
                    end
                end
            end
        end
    end
endmodule