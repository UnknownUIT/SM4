module key_expansion (
    input  wire [127:0] k_in,
    input  wire [31:0]  cki,
    
    output wire [127:0] k_out
);
    wire [31:0] X0, X1, X2, X3;
    wire [31:0] transform_in, transform_out;
    wire [7:0]  sbox_in0, sbox_in1, sbox_in2, sbox_in3;
    wire [7:0]  sbox_out0, sbox_out1, sbox_out2, sbox_out3;
    wire [31:0] sbox_out;

    assign {X0, X1, X2, X3} = k_in;
    assign transform_in = X1 ^ X2 ^ X3 ^ cki;
    assign {sbox_in0, sbox_in1, sbox_in2, sbox_in3} = transform_in;

    s_box inst0 (.s_in(sbox_in0), .s_out(sbox_out0));
    s_box inst1 (.s_in(sbox_in1), .s_out(sbox_out1));
    s_box inst2 (.s_in(sbox_in2), .s_out(sbox_out2));
    s_box inst3 (.s_in(sbox_in3), .s_out(sbox_out3));
    assign sbox_out = {sbox_out0, sbox_out1, sbox_out2, sbox_out3};

    assign transform_out = sbox_out ^ {sbox_out[18:0], sbox_out[31:19]} ^ {sbox_out[8:0], sbox_out[31:9]};
    assign k_out = {X1, X2, X3, (X0 ^ transform_out)};
endmodule