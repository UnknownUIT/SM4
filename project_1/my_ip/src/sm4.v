`timescale 1ns / 1ps

module sm4 (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         key_exp_start,
    input  wire         enc_dec_sel, // 0: enc, 1: dec
    input  wire [127:0] mkey,
    input  wire [127:0] sm4_in,
    input  wire         in_sync,
    
    output wire         key_exp_done,
    output wire [127:0] sm4_out,
    output wire         out_sync
);
    // Wires kết nối giữa CU và DP 
    wire       state;
    wire       key_exp_trigger;
    wire [4:0] round_cnt;
    wire [4:0] w_roundcnt;

    // Control Unit 
    control_unit inst0 (
        .clk             (clk),
        .rst_n           (rst_n),
        .key_exp_start   (key_exp_start),
        .enc_dec_sel     (enc_dec_sel),
        .in_sync         (in_sync),
        .state           (state),
        .key_exp_trigger (key_exp_trigger),
        .key_exp_done    (key_exp_done),
        .round_cnt       (round_cnt),
        .w_roundcnt      (w_roundcnt),
        .out_sync        (out_sync)
    );

    // Datapath 
    datapath inst1 (
        .clk             (clk),
        .rst_n           (rst_n),
        .mkey            (mkey),
        .sm4_in          (sm4_in),
        .state           (state),
        .key_exp_trigger (key_exp_trigger),
        .round_cnt       (round_cnt),
        .w_roundcnt      (w_roundcnt),
        .sm4_out         (sm4_out)
    );

endmodule