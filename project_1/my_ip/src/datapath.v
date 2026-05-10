`timescale 1ns / 1ps

module datapath (
    input  wire         clk,
    input  wire         rst_n,
    input  wire [127:0] mkey,
    input  wire [127:0] sm4_in,
    
    // Tín hiệu điều khiển từ CU
    input  wire         state,           
    input  wire         key_exp_trigger,
    input  wire [4:0]   round_cnt,
    input  wire [4:0]   w_roundcnt,
    
    output reg  [127:0] sm4_out
);

    localparam FK0 = 32'ha3b1bac6;
    localparam FK1 = 32'h56aa3350;
    localparam FK2 = 32'h677d9197;
    localparam FK3 = 32'hb27022dc;

    // --- DATA PATH CHO KEY EXPANSION ---
    reg  [127:0] round_in;
    wire [127:0] round_out;
    wire [31:0]  cki;

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n)
            round_in <= 128'b0;
        else if (key_exp_trigger) 
            round_in <= (mkey ^ {FK0,FK1,FK2,FK3});
        else if(state == 1'b1) // WORKING
            round_in <= round_out;
    end

    lut_cki inst4 (
        .r_cnt (round_cnt), 
        .cki   (cki)
    );

    key_expansion inst5 (
        .k_in  (round_in),  
        .cki   (cki),       
        .k_out (round_out)  
    );

    reg [31:0] ikey [0:31]; 
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < 32; i = i + 1) begin
                ikey[i] <= 32'b0;
            end
        end
        else begin
            if (state == 1'b1) begin
                ikey[w_roundcnt] <= round_out;
            end
        end
    end

    wire [127:0] result [0:31];
    reg  [127:0] r_result [0:30];
    wire [31:0]  word_0, word_1, word_2, word_3;
    wire [127:0] reversed_result_31;

    // Round 0 - tổ hợp (không có register trước)
    round round_0 (
        .r_in  (sm4_in),   
        .r_key (ikey[0]),   
        .r_out (result[0])  
    );
    
    genvar g;
    generate
        for (g = 1; g < 32; g = g + 1) begin : pipeline_stages
            always @(posedge clk or negedge rst_n) begin
                // FIX #3: 128'b0 thay vì 127'b0
                if (!rst_n) r_result[g-1] <= 128'b0;
                else        r_result[g-1] <= result[g-1];
            end
            
            round round_n (
                .r_in  (r_result[g-1]),
                .r_key (ikey[g]),       
                .r_out (result[g])     
            );
        end
    endgenerate

    assign {word_0, word_1, word_2, word_3} = result[31];
    assign reversed_result_31 = {word_3, word_2, word_1, word_0};

    // Output Register
    // FIX #3: 128'b0 thay vì 127'b0
    always @(posedge clk or negedge rst_n) begin 
        if (!rst_n) sm4_out <= 128'b0; 
        else        sm4_out <= reversed_result_31; 
    end

endmodule