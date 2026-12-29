`timescale 1ns / 1ps

`include "uvm_macros.svh"
import uvm_pkg::*;

// =====================================================================
//  UART_RX + ASCII_DECODER UVM testbench
//  변경 표시 : [ADD] 새로 추가 / [MOD] 기존 코드 수정
// =====================================================================

package uart_rx_pkg;
    typedef enum bit [1:0] {
        FASTER,
        NORMAL,
        SLOWER
    } kind_e;

    parameter BAUD_CLK = (100_000_000 / 9600);  // 10416
    parameter BAUD_PERIOD = (BAUD_CLK) * 10;
    parameter BAUD_FASTER = BAUD_PERIOD * 97 / 100;   // [MOD] 3% faster frame per bit
    parameter BAUD_SLOWER = BAUD_PERIOD * 103 / 100;  // [MOD] 3% slower frame per bit

endpackage


import uart_rx_pkg::*;
// uart interface decleation
interface uart_interface (
    input clk
);
    logic       rst;
    logic       rx;  // from PC
    logic       rx_done;
    logic [7:0] rx_data;
    // [ADD] ascii_decoder output
    logic       pop;
    logic       run_stop;
    logic       clear;
    logic       mode;
    // [ADD] observe only : uart_rx FSM state (0:IDLE 1:START 2:DATA 3:STOP)
    logic [1:0] rx_state;
    // [ADD] TB sideband (NOT DUT port) : driver -> mon_in
    kind_e      kind;
    bit   [9:0] interval;

    // [ADD] assertion
    // A1 : reset -> rx_done=0, rx_data=0, state=IDLE
    a_reset : assert property (@(posedge clk)
        rst |-> (rx_done == 1'b0 && rx_data == 8'h00 && rx_state == 2'd0))
        else `uvm_error("SVA", "A1 reset value error")
    // A2 : rx_done is 1 clk pulse
    a_done_pulse : assert property (@(posedge clk) disable iff (rst)
        rx_done |=> !rx_done)
        else `uvm_error("SVA", "A2 rx_done is not 1clk pulse")
    // A3 : pop == rx_done
    a_pop : assert property (@(posedge clk) disable iff (rst)
        (pop == rx_done))
        else `uvm_error("SVA", "A3 pop != rx_done")
    // A4 : run_stop / clear / mode onehot0
    a_onehot : assert property (@(posedge clk) disable iff (rst)
        $onehot0({run_stop, clear, mode}))
        else `uvm_error("SVA", "A4 decoder output is not onehot0")
    // A5 : no rx_done -> all decoder output 0
    a_no_done : assert property (@(posedge clk) disable iff (rst)
        !rx_done |-> !(pop || run_stop || clear || mode))
        else `uvm_error("SVA", "A5 decoder output without rx_done")
endinterface


// uart seq item
class uart_seq_item extends uvm_sequence_item;

    rand bit [7:0] send_data;  // range 0~255
    rand bit [9:0] interval;  // range 0~651 clk, unit 10clk
    rand kind_e    kind;  // [MOD] rand : uart frame baudrate mode.
    bit            rst;  // dut reset, active positive reset
    logic          rx_done;  // uart receive done, 1tick signal
    logic    [7:0] rx_data;  // uart receive data, sync with rx_done
    // [ADD] reset test
    rand bit          do_rst;     // 1 : reset during frame
    rand int unsigned rst_point;  // reset timing from frame start (clk)
    // [ADD] decoder output / FSM state
    logic          pop;
    logic          run_stop;
    logic          clear;
    logic          mode;
    logic    [1:0] rx_state;

    // [ADD] constraint
    constraint c_interval {
        interval inside {[0:651]};
        interval dist {0 :/ 25, [1:65] :/ 25, [66:325] :/ 25, [326:651] :/ 25};
    }
    constraint c_rst {
        soft do_rst == 0;
        rst_point inside {[1 : BAUD_CLK * 10 - 1]};
    }

    `uvm_object_utils_begin(uart_seq_item)
        `uvm_field_int(send_data, UVM_ALL_ON)
        `uvm_field_int(interval, UVM_ALL_ON)
        `uvm_field_enum(kind_e, kind, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "uart_seq_item");
        super.new(name);
    endfunction

    // [MOD] print decoder output
    function void debug_print(string name);
        `uvm_info(name, $sformatf(
                  "send_data = 0x%02h, interval = %0d, kind = %s, rst = %0d | rx_done = %0d, rx_data = 0x%02h, pop = %0d, run_stop = %0d, clear = %0d, mode = %0d",
                  send_data,
                  interval,
                  kind.name(),
                  rst,
                  rx_done,
                  rx_data,
                  pop,
                  run_stop,
                  clear,
                  mode
                  ), UVM_MEDIUM)
    endfunction

endclass


// sequence
class uart_rx_sequence extends uvm_sequence #(uart_seq_item);
    `uvm_object_utils(uart_rx_sequence)
    uart_seq_item seq_item;

    int run_count = 2;
    function new(string name = "uart_rx_seq");
        super.new(name);
    endfunction

    task body();
        `uvm_info("SEQ", " body !", UVM_LOW)
        seq_item = uart_seq_item::type_id::create("uart_seq_item");
        repeat (run_count) begin
            start_item(seq_item);  // request to wait until calling from driver
            if (!seq_item.randomize()) begin
                `uvm_fatal("SEQ", " fail seq_item randomized ")
            end
            seq_item.debug_print("SEQ");
            finish_item(seq_item);
        end
    endtask

endclass

// [ADD] sequence : 0x00 ~ 0xFF all ascii (NORMAL)
class uart_all_ascii_seq extends uvm_sequence #(uart_seq_item);
    `uvm_object_utils(uart_all_ascii_seq)
    uart_seq_item seq_item;

    function new(string name = "uart_all_ascii_seq");
        super.new(name);
    endfunction

    task body();
        `uvm_info("ASCII_SEQ", " body !", UVM_LOW)
        seq_item = uart_seq_item::type_id::create("uart_seq_item");
        for (int i = 0; i < 256; i++) begin
            start_item(seq_item);
            if (!seq_item.randomize() with {
                    send_data == i;
                    kind == NORMAL;
                }) begin
                `uvm_fatal("ASCII_SEQ", " fail seq_item randomized ")
            end
            seq_item.debug_print("ASCII_SEQ");
            finish_item(seq_item);
        end
    endtask
endclass

// [ADD] sequence : reset during START / DATA / STOP / IDLE -> next frame normal
class uart_reset_seq extends uvm_sequence #(uart_seq_item);
    `uvm_object_utils(uart_reset_seq)
    uart_seq_item seq_item;
    // reset timing from frame start : 0.25bit, 5bit, 9.25bit, 9.75bit
    int unsigned rst_points[4] = '{
        BAUD_CLK / 4,  // START
        BAUD_CLK * 5,  // DATA
        BAUD_CLK * 9 + BAUD_CLK / 4,  // STOP
        BAUD_CLK * 9 + BAUD_CLK * 3 / 4  // IDLE (after rx_done)
    };

    function new(string name = "uart_reset_seq");
        super.new(name);
    endfunction

    task body();
        `uvm_info("RST_SEQ", " body !", UVM_LOW)
        seq_item = uart_seq_item::type_id::create("uart_seq_item");
        foreach (rst_points[i]) begin
            // 1. frame with reset
            start_item(seq_item);
            if (!seq_item.randomize() with {
                    do_rst == 1;
                    rst_point == rst_points[i];
                    kind == NORMAL;
                }) begin
                `uvm_fatal("RST_SEQ", " fail seq_item randomized ")
            end
            seq_item.debug_print("RST_SEQ");
            finish_item(seq_item);
            // 2. normal frame after reset
            start_item(seq_item);
            if (!seq_item.randomize() with {
                    do_rst == 0;
                    kind == NORMAL;
                }) begin
                `uvm_fatal("RST_SEQ", " fail seq_item randomized ")
            end
            seq_item.debug_print("RST_SEQ");
            finish_item(seq_item);
        end
    endtask
endclass

// uart driver
class uart_rx_driver extends uvm_driver #(uart_seq_item);
    // factory registry
    `uvm_component_utils(uart_rx_driver)
    // virtual interface handle
    virtual uart_interface uart_vif;
    uart_seq_item seq_item;
    function new(string name = "uart_rx_drv", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("DRV", " build phase !", UVM_LOW)
        // To get virtual interface from uvm_config_db
        if (!(uvm_config_db#(virtual uart_interface)::get(
                this, "", "uart_vif", uart_vif
            ))) begin
            `uvm_fatal(" uart_rx_driver",
                       "uvm fatal error can't access uart_interface ")
        end
    endfunction

    task run_phase(uvm_phase phase);
        super.run_phase(phase);
        // To reset dut
        uart_vif.rst = 1;
        uart_vif.rx  = 1;
        @(negedge uart_vif.clk);
        @(negedge uart_vif.clk);
        uart_vif.rst = 0;

        // operating dut
        forever begin
            // to request to sequence for next seq_item
            seq_item_port.get_next_item(seq_item);
            //drive.
            @(negedge uart_vif.clk);
            uart_vif.rst = 0;
            // [ADD] sideband for mon_in (TB only)
            uart_vif.kind     = seq_item.kind;
            uart_vif.interval = seq_item.interval;
            // call uart_sender task
            if (seq_item.do_rst) begin
                uart_sender_with_reset(seq_item);  // [ADD] reset test
            end else begin
                uart_sender(seq_item.send_data, seq_item.kind);  // [MOD] NORMAL -> kind
            end
            for (int i = 0; i < seq_item.interval; i++) begin
                #10;
            end
            seq_item_port.item_done();
        end
    endtask

    // arg : send_data, baud rate mode : kind  FASTER , NORMAL, SLOWER
    task uart_sender(bit [7:0] send_data, kind_e kind);
        // rx start
        uart_vif.rx = 0;
        if (kind == NORMAL) #(BAUD_PERIOD);
        else if (kind == FASTER) #(BAUD_FASTER);
        else if (kind == SLOWER) #(BAUD_SLOWER);
        // rx data tranceive
        for (int i = 0; i < 8; i++) begin
            uart_vif.rx = send_data[i];
            if (kind == NORMAL) #(BAUD_PERIOD);
            else if (kind == FASTER) #(BAUD_FASTER);
            else if (kind == SLOWER) #(BAUD_SLOWER);
        end
        uart_vif.rx = 1;
        if (kind == NORMAL) #(BAUD_PERIOD);
        else if (kind == FASTER) #(BAUD_FASTER);
        else if (kind == SLOWER) #(BAUD_SLOWER);
    endtask

    // [ADD] reset during frame : rst_point clk after start -> rst 10clk -> idle 1bit
    task uart_sender_with_reset(uart_seq_item item);
        fork
            begin
                fork
                    uart_sender(item.send_data, item.kind);
                    begin
                        repeat (item.rst_point) @(negedge uart_vif.clk);
                        uart_vif.rst = 1;
                    end
                join_any
                disable fork;  // stop sending frame
            end
        join
        uart_vif.rx = 1;  // line idle
        repeat (10) @(negedge uart_vif.clk);
        uart_vif.rst = 0;
        #(BAUD_PERIOD);  // idle 1bit before next frame
    endtask
endclass

`uvm_analysis_imp_decl(_in)
`uvm_analysis_imp_decl(_out)
class uart_rx_monitor_in extends uvm_monitor;
    // factory registy
    `uvm_component_utils(uart_rx_monitor_in)
    // analysis port
    uvm_analysis_port #(uart_seq_item) in_port;

    // virtual interface handle
    virtual uart_interface uart_vif;
    uart_seq_item seq_item;

    function new(string name = "uart_rx_mon_in", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("MON_IN", " build phase !", UVM_LOW)
        // To get virtual interface from uvm_config_db
        if (!(uvm_config_db#(virtual uart_interface)::get(
                this, "", "uart_vif", uart_vif
            ))) begin
            `uvm_fatal("MON_IN", "uvm fatal error can't access uart_interface ")
        end
        in_port = new("in_port", this);
    endfunction

    // mon_in run task
    // 1. to collect rx data
    // 2. to get kind / interval from sideband
    // 3. to excute scb, cov write_in(seq_item)
    task run_phase(uvm_phase phase);
        super.run_phase(phase);
        `uvm_info("MON_IN", " run phase !", UVM_LOW)
        forever begin
            // start check rx 1->0
            @(negedge uart_vif.rx);  // [MOD] wait(!rx) -> falling edge
            if (uart_vif.rst) continue;
            seq_item = uart_seq_item::type_id::create("seq_mon_in");  // [MOD] new item per frame
            seq_item.interval = uart_vif.interval;  // [MOD] sideband
            seq_item.rst      = uart_vif.rst;
            seq_item.kind     = uart_vif.kind;  // [MOD] sideband
            fork
                begin
                    fork
                        begin
                            uart_rx_collector(seq_item.send_data);
                            in_port.write(seq_item);  // [MOD] write at 8.5bit (before rx_done)
                            #(BAUD_PERIOD);  // wait until stop bit center
                        end
                        @(posedge uart_vif.rst);  // [ADD] abort frame on reset
                    join_any
                    disable fork;
                end
            join
        end
    endtask

    // uart_rx_collector : to collect rx data
    task uart_rx_collector(output bit [7:0] expect_send_data);
        #(BAUD_PERIOD / 2);
        for (int i = 0; i < 8; i++) begin
            #(BAUD_PERIOD);
            expect_send_data[i] = uart_vif.rx;
        end
        // [MOD] stop bit wait -> moved to run_phase
    endtask
endclass

class uart_rx_monitor_out extends uvm_monitor;
    // factory registy
    `uvm_component_utils(uart_rx_monitor_out)
    // virtual interface handle
    virtual uart_interface uart_vif;
    // analysis port
    uvm_analysis_port #(uart_seq_item) out_port;
    // seq_item
    uart_seq_item seq_item;
    function new(string name = "uart_rx_mon_out", uvm_component parent);
        super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("MON_OUT", " build phase !", UVM_LOW)
        // To get virtual interface from uvm_config_db
        if (!(uvm_config_db#(virtual uart_interface)::get(
                this, "", "uart_vif", uart_vif
            ))) begin
            `uvm_fatal("MON_OUT",
                       "uvm fatal error can't access uart_interface ")
        end
        out_port = new("out_port", this);
    endfunction
    // mon_out run task
    // 1. posedge clk + 1ns : rx_done "1" -> rx_data, decoder output read -> scb, cov write_out
    // 2. reset rising -> reset event (with FSM state before reset)
    task run_phase(uvm_phase phase);
        bit       prev_rst = 0;  // [ADD]
        bit [1:0] prev_state = 0;  // [ADD]
        super.run_phase(phase);
        `uvm_info("MON_OUT", " run phase !", UVM_LOW)
        forever begin
            @(posedge uart_vif.clk);  // [MOD] @(rx_done) -> posedge clk + 1ns
            #1;
            if (uart_vif.rst && !prev_rst) begin  // [ADD] reset event
                seq_item = uart_seq_item::type_id::create("seq_mon_out");
                seq_item.rst      = 1;
                seq_item.rx_state = prev_state;
                out_port.write(seq_item);
            end else if (!uart_vif.rst && uart_vif.rx_done) begin
                seq_item = uart_seq_item::type_id::create("seq_mon_out");  // [MOD] new item
                seq_item.rx_done  = uart_vif.rx_done;
                seq_item.rx_data  = uart_vif.rx_data;
                seq_item.pop      = uart_vif.pop;  // [ADD]
                seq_item.run_stop = uart_vif.run_stop;  // [ADD]
                seq_item.clear    = uart_vif.clear;  // [ADD]
                seq_item.mode     = uart_vif.mode;  // [ADD]
                seq_item.rx_state = uart_vif.rx_state;
                seq_item.interval = 0;
                seq_item.rst      = 0;
                seq_item.kind     = uart_vif.kind;
                out_port.write(seq_item);  // -> analysis_imp_out, scb write_out()
            end
            prev_rst   = uart_vif.rst;
            prev_state = uart_vif.rx_state;
        end
    endtask
endclass

// uart rx in agent
class uart_agent_in extends uvm_agent;
    // factory registy
    `uvm_component_utils(uart_agent_in)
    uart_rx_driver                 drv;
    uart_rx_monitor_in             mon_in;
    uvm_sequencer #(uart_seq_item) sqr;

    function new(string name = "uart_agt_in", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("AGT_IN", " build phase !", UVM_LOW)
        drv    = uart_rx_driver::type_id::create("drv", this);
        mon_in = uart_rx_monitor_in::type_id::create("mon_in", this);
        sqr    = uvm_sequencer#(uart_seq_item)::type_id::create("sqr", this);
    endfunction

    // TLM 1.0 connect : sequencer -> driver
    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        `uvm_info("AGT_IN", " connect phase !", UVM_LOW)
        // uvm_sequencer sqr seq_item_export -> driver seq_item_port
        drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction

endclass

// uart rx out agent
class uart_agent_out extends uvm_agent;
    // factory registy
    `uvm_component_utils(uart_agent_out)
    uart_rx_monitor_out mon_out;

    function new(string name = "uart_agt_out", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("AGT_OUT", " build phase !", UVM_LOW)
        mon_out = uart_rx_monitor_out::type_id::create("mon_out", this);
    endfunction
endclass

class uart_rx_scoreboard extends uvm_scoreboard;
    // factory registy
    `uvm_component_utils(uart_rx_scoreboard)
    // uvm analysis_imp in port
    uvm_analysis_imp_in #(uart_seq_item, uart_rx_scoreboard) imp_in;  // imp_in -> write_in : mon_in->write()
    // uvm analysis_imp out port
    uvm_analysis_imp_out #(uart_seq_item, uart_rx_scoreboard) imp_out;  // imp_out -> write_out : mon_out->write()

    function new(string name = "uart_rx_scb", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("SCB", " build phase !", UVM_LOW)
        imp_in  = new("imp_in", this);
        imp_out = new("imp_out", this);
    endfunction

    uart_seq_item exp_q[$];  // [MOD] expect_data -> expect queue
    int pass_cnt = 0, fail_cnt = 0, total_cnt = 0;
    int rx_fail_cnt = 0, dec_fail_cnt = 0, rst_cnt = 0;  // [ADD]

    // [ADD] reference model : ascii_decoder -> {pop, run_stop, clear, mode}
    function bit [3:0] ref_decode(bit [7:0] ascii);
        case (ascii)
            8'h52, 8'h72: return 4'b1100;  // 'R','r' : run_stop
            8'h43, 8'h63: return 4'b1010;  // 'C','c' : clear
            8'h55, 8'h75: return 4'b1001;  // 'U','u' : mode
            default:      return 4'b1000;  // pop only
        endcase
    endfunction

    function void write_in(uart_seq_item t);
        // store expect data for pass/fail
        exp_q.push_back(t);  // [MOD]
        t.debug_print("SCB_IN");
    endfunction

    function void write_out(uart_seq_item t);
        uart_seq_item exp;
        bit [3:0] exp_dec, act_dec;
        bit rx_ok, dec_ok;
        // [ADD] reset event -> flush expect queue
        if (t.rst) begin
            rst_cnt++;
            `uvm_info("SCB", $sformatf("reset event (state = %0d), flush %0d expect", t.rx_state, exp_q.size()), UVM_LOW)
            exp_q.delete();
            return;
        end
        total_cnt++;
        // [ADD] CHK3 : rx_done without expect
        if (exp_q.size() == 0) begin
            fail_cnt++;
            `uvm_error("SCB", $sformatf("unexpected rx_done, rx_data = 0x%02h", t.rx_data))
            return;
        end
        exp = exp_q.pop_front();
        // CHK1 : uart_rx  -> rx_data == send_data
        rx_ok   = (t.rx_data === exp.send_data);
        // CHK2 : decoder -> output == ref_decode(rx_data)
        exp_dec = ref_decode(t.rx_data);
        act_dec = {t.pop, t.run_stop, t.clear, t.mode};
        dec_ok  = (act_dec === exp_dec);
        // pass/fail
        if (rx_ok && dec_ok) begin
            pass_cnt++;
            t.debug_print("SCB_PASS");
        end else begin
            fail_cnt++;
            if (!rx_ok) rx_fail_cnt++;
            if (!dec_ok) dec_fail_cnt++;
            t.debug_print("SCB_FAIL");
            `uvm_error("SCB", $sformatf(
                       "kind = %s, exp rx_data = 0x%02h, exp dec = %4b, act dec = %4b",
                       exp.kind.name(), exp.send_data, exp_dec, act_dec))
        end
    endfunction

    // [ADD] report
    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        if (exp_q.size() != 0) begin
            `uvm_error("SCB", $sformatf("missing rx_done : %0d expect remain", exp_q.size()))
        end
        `uvm_info("SCB", "************************", UVM_NONE)
        `uvm_info("SCB", $sformatf(" total_cnt    = %4d", total_cnt), UVM_NONE)
        `uvm_info("SCB", $sformatf(" pass_cnt     = %4d", pass_cnt), UVM_NONE)
        `uvm_info("SCB", $sformatf(" fail_cnt     = %4d", fail_cnt), UVM_NONE)
        `uvm_info("SCB", $sformatf("  - rx_fail   = %4d", rx_fail_cnt), UVM_NONE)
        `uvm_info("SCB", $sformatf("  - dec_fail  = %4d", dec_fail_cnt), UVM_NONE)
        `uvm_info("SCB", $sformatf(" reset_event  = %4d", rst_cnt), UVM_NONE)
        `uvm_info("SCB", "************************", UVM_NONE)
    endfunction
endclass

// [ADD] coverage : imp_in -> write_in, imp_out -> write_out
class uart_rx_coverage extends uvm_component;
    `uvm_component_utils(uart_rx_coverage)
    uvm_analysis_imp_in #(uart_seq_item, uart_rx_coverage) imp_in;
    uvm_analysis_imp_out #(uart_seq_item, uart_rx_coverage) imp_out;

    uart_seq_item in_item;
    uart_seq_item out_item;

    // input side : send data / baud kind / interval
    covergroup cg_in;
        option.per_instance = 1;
        cp_data: coverpoint in_item.send_data {
            bins all_data[] = {[0:255]};
        }
        cp_kind: coverpoint in_item.kind {
            bins faster = {FASTER};
            bins normal = {NORMAL};
            bins slower = {SLOWER};
        }
        cp_interval: coverpoint in_item.interval {
            bins b2b       = {0};
            bins short_gap = {[1:65]};
            bins mid_gap   = {[66:325]};
            bins long_gap  = {[326:651]};
        }
        cx_kind_interval: cross cp_kind, cp_interval;
    endgroup

    // output side : decoder command
    covergroup cg_out;
        option.per_instance = 1;
        cp_cmd: coverpoint {out_item.pop, out_item.run_stop, out_item.clear, out_item.mode} {
            bins run_stop = {4'b1100};
            bins clear    = {4'b1010};
            bins mode     = {4'b1001};
            bins pop_only = {4'b1000};
        }
        cp_char: coverpoint out_item.rx_data {
            bins R_upper = {8'h52};
            bins r_lower = {8'h72};
            bins C_upper = {8'h43};
            bins c_lower = {8'h63};
            bins U_upper = {8'h55};
            bins u_lower = {8'h75};
        }
    endgroup

    // reset : FSM state when reset
    covergroup cg_rst;
        option.per_instance = 1;
        cp_rst_state: coverpoint out_item.rx_state {
            bins idle  = {2'd0};
            bins start = {2'd1};
            bins data  = {2'd2};
            bins stop  = {2'd3};
        }
    endgroup

    function new(string name = "uart_rx_cov", uvm_component parent);
        super.new(name, parent);
        cg_in  = new();
        cg_out = new();
        cg_rst = new();
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("COV", " build phase !", UVM_LOW)
        imp_in  = new("imp_in", this);
        imp_out = new("imp_out", this);
    endfunction

    function void write_in(uart_seq_item t);
        in_item = t;
        cg_in.sample();
    endfunction

    function void write_out(uart_seq_item t);
        out_item = t;
        if (t.rst) cg_rst.sample();
        else cg_out.sample();
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("COV", "************************", UVM_NONE)
        `uvm_info("COV", "*** Coverage Report ****", UVM_NONE)
        `uvm_info("COV", $sformatf(" cg_in          = %6.2f", cg_in.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf("  - data        = %6.2f", cg_in.cp_data.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf("  - kind        = %6.2f", cg_in.cp_kind.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf("  - interval    = %6.2f", cg_in.cp_interval.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf("  - kind x itv  = %6.2f", cg_in.cx_kind_interval.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf(" cg_out         = %6.2f", cg_out.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf("  - cmd         = %6.2f", cg_out.cp_cmd.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf("  - char        = %6.2f", cg_out.cp_char.get_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf(" cg_rst         = %6.2f", cg_rst.get_coverage()), UVM_NONE)
        `uvm_info("COV", "************************", UVM_NONE)
    endfunction
endclass

class uart_rx_environment extends uvm_env;
    // factory registy
    `uvm_component_utils(uart_rx_environment)
    uart_agent_in      agt_in;
    uart_agent_out     agt_out;
    uart_rx_scoreboard scb;
    uart_rx_coverage   cov;  // [ADD]
    function new(string name = "uart_rx_env", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info("ENV", " build phase !", UVM_LOW)
        agt_in  = uart_agent_in::type_id::create("agt_in", this);
        agt_out = uart_agent_out::type_id::create("agt_out", this);
        scb     = uart_rx_scoreboard::type_id::create("scb", this);
        cov     = uart_rx_coverage::type_id::create("cov", this);  // [ADD]
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        `uvm_info("ENV", " connect phase !", UVM_LOW)
        //`uvm_analysis_imp_decl(_in)
        //`uvm_analysis_imp_decl(_out)
        // To connect mon_in analysis_port -> scb analysis_imp_in : write_in
        agt_in.mon_in.in_port.connect(scb.imp_in);
        // To connect mon_out analysis_port -> scb analysis_imp_out : write_out
        agt_out.mon_out.out_port.connect(scb.imp_out);
        // [ADD] To connect mon_in / mon_out analysis_port -> cov imp_in / imp_out
        agt_in.mon_in.in_port.connect(cov.imp_in);
        agt_out.mon_out.out_port.connect(cov.imp_out);
    endfunction

endclass

class uvm_test_uart extends uvm_test;
    // factory registy
    `uvm_component_utils(uvm_test_uart)
    uart_rx_environment env;
    uart_rx_sequence    seq;
    uart_reset_seq      rst_seq;  // [ADD]
    uart_all_ascii_seq  ascii_seq;  // [ADD]

    function new(string name = "uvm_test_uart", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env       = uart_rx_environment::type_id::create("env", this);
        seq       = uart_rx_sequence::type_id::create("seq", this);
        rst_seq   = uart_reset_seq::type_id::create("rst_seq", this);  // [ADD]
        ascii_seq = uart_all_ascii_seq::type_id::create("ascii_seq", this);  // [ADD]
    endfunction

    task run_phase(uvm_phase phase);
        super.run_phase(phase);
        `uvm_info("uvm test run", " run phase !", UVM_LOW)
        phase.raise_objection(this);
        rst_seq.start(env.agt_in.sqr);    // [ADD] 1. reset test
        ascii_seq.start(env.agt_in.sqr);  // [ADD] 2. 0x00~0xFF all ascii
        seq.run_count = 100;              // [ADD] 3. random (kind, interval)
        seq.start(env.agt_in.sqr);
        phase.drop_objection(this);
        #10;
    endtask

    function void end_of_elaboration_phase(uvm_phase phase);
        uvm_root::get().print_topology();
    endfunction
endclass

module tb_uart_uvm ();
    logic clk = 0;
    uart_interface uart_if (clk);

    always #5 clk = ~clk;

    uart_top dut (
        .clk     (clk),
        .rst     (uart_if.rst),
        .rx      (uart_if.rx),        // from PC
        .rx_done (uart_if.rx_done),
        .rx_data (uart_if.rx_data),
        .pop     (uart_if.pop),       // [ADD]
        .run_stop(uart_if.run_stop),  // [ADD]
        .clear   (uart_if.clear),     // [ADD]
        .mode    (uart_if.mode)       // [ADD]
    );

    // [ADD] observe uart_rx FSM state (assertion / coverage)
    assign uart_if.rx_state = dut.U_UART_RX.c_state;

    // [ADD] fsdb dump for verdi
    initial begin
        $fsdbDumpfile("wave.fsdb");
        $fsdbDumpvars(0, tb_uart_uvm);
        $fsdbDumpSVA;
    end

    initial begin
        uvm_config_db#(virtual uart_interface)::set(null, "*", "uart_vif",
                                                    uart_if);
        run_test("uvm_test_uart");
        $finish;
    end


endmodule
