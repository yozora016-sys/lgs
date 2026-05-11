`timescale 1ns/1ps

module top_lock_system (
    input  clk,
    inout  sda,
    output scl,
    input  [3:0] row_in,
    output [2:0] col_out,
    output led_status,
    output relay_ctrl 
);

    reg [7:0] rst_cnt = 0; wire rst_n = (rst_cnt == 8'hFF);
    always @(posedge clk) if (rst_cnt != 8'hFF) rst_cnt <= rst_cnt + 1;

    reg [24:0] timer = 0; 
    reg disp_refresh = 0;
    always @(posedge clk) begin
        if (!rst_n) begin 
            timer <= 0;    
            disp_refresh <= 0; 
        end 
        else begin
            if (timer >= 2_700_000 - 1) begin 
                disp_refresh <= 1; 
                timer <= 0; 
            end 
            else begin disp_refresh <= 0; timer <= timer + 1; end
        end
    end

    wire [3:0] key_val; wire key_valid;
    keypad_scanner u_keypad (.clk(clk), .rst_n(rst_n), .row_in(row_in), .col_out(col_out), .key_val(key_val), .key_valid(key_valid));

    wire [2:0] lock_state, pw_count;
    wire [3:0] d0, d1, d2, d3;
    
    //flash
    wire req_rd, req_wr, rd_done, wr_done;
    wire [15:0] data_to_flash, data_from_flash;

    password_fsm u_fsm (
        .clk(clk), .rst_n(rst_n), .key_val(key_val), .key_valid(key_valid),
        .state(lock_state), .count(pw_count), .digit0(d0), .digit1(d1), .digit2(d2), .digit3(d3),
        .req_flash_read(req_rd), .req_flash_write(req_wr), 
        .flash_data_out(data_to_flash), .flash_data_in(data_from_flash),
        .flash_read_done(rd_done), .flash_write_done(wr_done)
    );

    //module flash
    flash_ctrl u_flash (
        .clk(clk), .rst_n(rst_n),
        .req_read(req_rd), .req_write(req_wr),
        .pw_in(data_to_flash), .pw_out(data_from_flash),
        .busy(), .read_done(rd_done), .write_done(wr_done)
    );
    
    //hiển thị
    wire [63:0] line0 = "   "; 
    reg [63:0] line1;
    always @(*) begin
        case (lock_state)
            3'd0: line1 = " PASS: "; 3'd1: line1 = " OPEN  "; 3'd2: line1 = " ERROR "; 
            3'd3: line1 = " NEW PW:"; 3'd4: line1 = " SET OK "; 3'd5: line1 = " BOOT.. "; 3'd6: line1 = " SAVING ";
            default: line1 = " PASS: ";
        endcase
    end
    wire [7:0] char0 = (pw_count > 0) ? (d0 + 8'h30) : "-"; 
    wire [7:0] char1 = (pw_count > 1) ? (d1 + 8'h30) : "-";
    wire [7:0] char2 = (pw_count > 2) ? (d2 + 8'h30) : "-";
    wire [7:0] char3 = (pw_count > 3) ? (d3 + 8'h30) : "-";
    wire [63:0] line2 = {"  ", char0, char1, char2, char3, "  "}; 
    wire [63:0] line3 = "*SET #OK"; 

    wire i2c_en, i2c_start, i2c_stop, i2c_rw, i2c_ack, i2c_busy, i2c_sda_drive;
    wire [7:0] i2c_data; assign sda = i2c_sda_drive ? 1'b0 : 1'bz;

    oled_ctrl u_oled (.clk(clk), .rst_n(rst_n), .line0(line0), .line1(line1), .line2(line2), .line3(line3), .refresh(disp_refresh), .bus_grant(1'b1), .i2c_en(i2c_en), .i2c_cmd_start(i2c_start), .i2c_cmd_stop(i2c_stop), .i2c_rw(i2c_rw), .i2c_data_wr(i2c_data), .i2c_send_ack(i2c_ack), .i2c_busy_in(i2c_busy));
    
    i2c_master #(.CLK_HZ(27_000_000), .I2C_HZ(400_000)) u_i2c (.clk(clk), .rst_n(rst_n), .en(i2c_en), .cmd_start(i2c_start), .cmd_stop(i2c_stop), .rw(i2c_rw), .data_wr(i2c_data), .send_ack(i2c_ack), .busy(i2c_busy), .scl(scl), .sda_in(sda), .sda_drive_low(i2c_sda_drive));

    //led relay
    assign led_status = (lock_state == 3'd1 || lock_state == 3'd4) ? 1'b0 : 1'b1;
    assign relay_ctrl = (lock_state == 3'd1) ? 1'b1 : 1'b0;

endmodule