`timescale 1ns / 1ps

module control_unit (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       key_exp_start,
    input  wire       enc_dec_sel, // 0: enc, 1: dec
    input  wire       in_sync,
    
    output reg        state,       // 0: IDLE, 1: WORKING
    output wire       key_exp_trigger,
    output wire       key_exp_done,
    output reg  [4:0] round_cnt,   // Truyền sang DP cho get_cki
    output wire [4:0] w_roundcnt,  // Truyền sang DP để ghi ikey
    output wire       out_sync
);

    localparam IDLE    = 1'b0;
    localparam WORKING = 1'b1;

    reg [31:0] sync_temp;

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            state <= IDLE;
        end
        else if (round_cnt == 5'd31) begin
            state <= IDLE;
        end
        else if (key_exp_start) begin
            state <= WORKING;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            round_cnt <= 5'd0;
        end
        else if (round_cnt == 5'd31) begin
            round_cnt <= 5'd0;
        end 
        else if (state == WORKING) begin
            round_cnt <= round_cnt + 1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_temp <= 32'b0;
        end
        else begin
            sync_temp <= {sync_temp[30:0], in_sync};
        end
    end

    assign key_exp_done    = (state == WORKING) && (round_cnt == 5'd31);
    assign key_exp_trigger = (state == IDLE) && key_exp_start;
    assign w_roundcnt      = enc_dec_sel ? (5'd31 - round_cnt) : round_cnt;
    assign out_sync        = sync_temp[31];

endmodule