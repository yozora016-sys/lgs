// ============================================================
//   1. Đặt addr / data_wr / rw / cmd_start / cmd_stop
//   2. Pulse en = 1 (1 clock)
//   3. Chờ busy = 0
//   4. Đọc data_rd
// ============================================================
`timescale 1ns/1ps

module i2c_master #(
    parameter CLK_HZ  = 50_000_000,
    parameter I2C_HZ  = 100_000
)(
    input        clk,
    input        rst_n,

    input        en,          // start operation (1-clock pulse)
    input        cmd_start,   // send START before byte
    input        cmd_stop,    // send STOP  after  byte
    input        rw,          // 0=write, 1=read
    input  [7:0] data_wr,     // byte to write
    input        send_ack,    // ACK to send after read (0=ACK, 1=NACK)
    output reg [7:0] data_rd, // byte received
    output reg   busy,

    // ---------- I2C pins ----------
    output reg   scl,
    input        sda_in,
    output reg   sda_drive_low
);

    // Quarter-period divider  (4 phases per bit)
    localparam integer QDIV = CLK_HZ / (I2C_HZ * 4);

    // FSM states
    localparam [4:0]
        S_IDLE     = 5'd0,
        S_START_A  = 5'd1,   // SDA low while SCL high
        S_START_B  = 5'd2,   // SCL low
        S_WR_SCL_L = 5'd3,   // output bit, SCL low
        S_WR_SCL_H = 5'd4,   // SCL high (sample)
        S_WR_SCL_L2= 5'd5,   // SCL low again
        S_ACK_SCL_L= 5'd6,   // ACK: release SDA, SCL low
        S_ACK_SCL_H= 5'd7,   // ACK: SCL high
        S_ACK_SCL_L2=5'd8,   // ACK: SCL low
        S_STOP_A   = 5'd9,   // SDA=0, SCL=0 (chuẩn bị STOP)
        S_STOP_B   = 5'd10,  // SDA=0, SCL=1 (giữ trước khi SDA lên)
        S_STOP_C   = 5'd11,  // SDA=1, SCL=1 (STOP condition)
        S_DONE     = 5'd12;

    reg [4:0]  state;
    reg [31:0] timer;
    reg [2:0]  bit_cnt;
    reg [7:0]  shift;


    //ham dem
    task next_after(input [31:0] ticks, input [4:0] nxt);
    begin
        if (timer == ticks - 1) begin
            timer <= 0;
            state <= nxt;
        end else
            timer <= timer + 1;
    end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            scl      <= 1'b1;
            sda_drive_low <= 1'b0;
            busy     <= 1'b0;
            data_rd  <= 8'h00;
            timer    <= 0;
            bit_cnt  <= 7;
            shift    <= 0;
        end else begin
            case (state)

            // idle
            S_IDLE: begin
                //scl     <= 1'b1;
                //sda_drive_low <= 1'b0;
                busy    <= 1'b0;
                if (en) begin
                    busy    <= 1'b1;
                    shift   <= data_wr;
                    bit_cnt <= 7;
                    timer   <= 0;
                    if (cmd_start)
                        state <= S_START_A;
                    else begin
                        scl   <= 1'b0;
                        state <= S_WR_SCL_L;
                    end
                end
            end

            //start
            S_START_A: begin          // SDA=0, SCL=1
                sda_drive_low <= 1'b1;
                next_after(QDIV, S_START_B);
            end
            S_START_B: begin          // SCL=0
                scl <= 1'b0;
                next_after(QDIV, S_WR_SCL_L);
            end

            //write read
            S_WR_SCL_L: begin
                // output bit (MSB first)
                if (!rw) begin
                    sda_drive_low <= ~shift[7];
                end else begin
                    sda_drive_low <= 1'b0;  // release for read
                end
                scl <= 1'b0;
                next_after(QDIV, S_WR_SCL_H);
            end
            S_WR_SCL_H: begin
                scl <= 1'b1;
                if (rw) begin
                    shift <= {shift[6:0], sda_in};  // sample
                end
                next_after(QDIV, S_WR_SCL_L2);
            end
            S_WR_SCL_L2: begin
                scl <= 1'b0;
                if (timer == QDIV - 1) begin
                    timer <= 0;
                    if (bit_cnt == 0) begin
                        // all bits done → ACK
                        state <= S_ACK_SCL_L;
                        if (rw) data_rd <= shift;
                    end else begin
                        bit_cnt <= bit_cnt - 1;
                        // Chỉ shift trái ở write mode để chuẩn bị bit tiếp theo
                        // Read mode KHÔNG shift thêm – bit đã được shift vào trong S_WR_SCL_H
                        if (!rw) shift <= {shift[6:0], 1'b0};
                        state   <= S_WR_SCL_L;
                    end
                end else
                    timer <= timer + 1;
            end

            // ---- ACK / NACK ----------------------------------------
            S_ACK_SCL_L: begin
                // Write: receive ACK  (release SDA)
                // Read : send ACK/NACK
                if (!rw) begin
                    sda_drive_low <= 1'b0;   // release → slave pulls low for ACK
                end else begin
                    sda_drive_low <= ~send_ack; // ACK=drive low, NACK=release
                end
                scl <= 1'b0;
                next_after(QDIV, S_ACK_SCL_H);
            end
            S_ACK_SCL_H: begin
                scl <= 1'b1;
                next_after(QDIV, S_ACK_SCL_L2);
            end
            S_ACK_SCL_L2: begin
                scl <= 1'b0;
                sda_drive_low <= 1'b0;
                if (timer == QDIV - 1) begin
                    timer <= 0;
                    if (cmd_stop)
                        state <= S_STOP_A;
                    else
                        state <= S_DONE;
                end else
                    timer <= timer + 1;
            end

            // ---- STOP condition -------------------------------------
            // Chuẩn I2C: SCL=0 → SDA=0 → SCL=1 → SDA=1
            S_STOP_A: begin
                // Đảm bảo SDA=0 trong khi SCL=0
                sda_drive_low <= 1'b1;
                scl     <= 1'b0;
                next_after(QDIV, S_STOP_B);
            end
            S_STOP_B: begin
                // Kéo SCL lên HIGH trong khi SDA vẫn=0
                sda_drive_low <= 1'b1;
                scl     <= 1'b1;
                next_after(QDIV, S_STOP_C);
            end
            S_STOP_C: begin
                // Nhả SDA lên HIGH qua pull-up → tạo STOP condition
                sda_drive_low <= 1'b0;
                next_after(QDIV, S_DONE);
            end

            // ---- DONE ----------------------------------------------
            S_DONE: begin
                busy  <= 1'b0;
                state <= S_IDLE;
            end

            default: state <= S_IDLE;
            endcase
        end
    end

endmodule
