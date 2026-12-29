`timescale 1ns / 1ps

// =============================================================
// uart_top : UVM 검증용 DUT top
//   baud_tick_gen -> uart_rx -> ascii_decoder
//   rx_data / rx_done 은 RX 단독 체크를 위해 포트로 노출
// =============================================================
module uart_top (
    input        clk,
    input        rst,
    input        rx,        // from PC (serial)
    // uart_rx 출력 (RX 체크용 관찰 포트)
    output [7:0] rx_data,
    output       rx_done,
    // ascii_decoder 출력
    output       pop,
    output       run_stop,
    output       clear,
    output       mode
);

    wire w_b_tick;

    baud_tick_gen U_BAUD_TICK_GEN (
        .clk   (clk),
        .rst   (rst),
        .b_tick(w_b_tick)
    );

    uart_rx U_UART_RX (
        .clk    (clk),
        .rst    (rst),
        .b_tick (w_b_tick),
        .rx     (rx),
        .rx_data(rx_data),
        .rx_done(rx_done)
    );

    ascii_decoder U_ASCII_DECODER (
        .enable  (rx_done),
        .ascii   (rx_data),
        .pop     (pop),
        .run_stop(run_stop),
        .clear   (clear),
        .mode    (mode)
    );

endmodule
