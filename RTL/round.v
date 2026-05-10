module round (
    input  wire [127:0] r_in,
    input  wire [31:0]  r_key,
    
    output wire [127:0] r_out
);
    wire [31:0] X0, X1, X2, X3;
    wire [31:0] transform_in, transform_out;
    wire [7:0]  sbox_in0, sbox_in1, sbox_in2, sbox_in3;
    wire [7:0]  sbox_out0, sbox_out1, sbox_out2, sbox_out3;
    wire [31:0] sbox_out;

    assign {X0, X1, X2, X3} = r_in;
    assign transform_in = X1 ^ X2 ^ X3 ^ r_key;
    assign {sbox_in0, sbox_in1, sbox_in2, sbox_in3} = transform_in;

    s_box inst0 (.s_in(sbox_in0), .s_out(sbox_out0));
    s_box inst1 (.s_in(sbox_in1), .s_out(sbox_out1));
    s_box inst2 (.s_in(sbox_in2), .s_out(sbox_out2));
    s_box inst3 (.s_in(sbox_in3), .s_out(sbox_out3));
    assign sbox_out = {sbox_out0, sbox_out1, sbox_out2, sbox_out3};

    assign transform_out = sbox_out ^ {sbox_out[29:0], sbox_out[31:30]} ^ {sbox_out[21:0], sbox_out[31:22]} ^ {sbox_out[13:0], sbox_out[31:14]} ^ {sbox_out[7:0], sbox_out[31:8]};
    assign r_out = {X1, X2, X3, (X0 ^ transform_out)};
endmodule