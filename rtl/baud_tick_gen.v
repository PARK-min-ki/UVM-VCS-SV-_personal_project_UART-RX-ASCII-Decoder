`timescale 1ns / 1ps

// uart.v 에서 분리 (내용 수정 없음)
module baud_tick_gen (
    input  clk,
    input  rst,
    output b_tick
);
    // 100Mhz -> 9600hz(T: 104.166us)
    parameter b_count = 100_000_000 / (9600*16);  // baud_rate x16 oversampling tick
    reg [$clog2(b_count)-1:0] counter_reg;
    reg tick_reg;

    assign b_tick = tick_reg;

    always @(posedge clk, posedge rst) begin
        if (rst) begin
            counter_reg <= 0;
            tick_reg    <= 1'b0;
        end else begin
            counter_reg <= counter_reg + 1;
            if (counter_reg == (b_count - 1)) begin
                tick_reg    <= 1'b1;
                counter_reg <= 0;
            end else begin
                tick_reg <= 1'b0;
            end
        end
    end

endmodule
