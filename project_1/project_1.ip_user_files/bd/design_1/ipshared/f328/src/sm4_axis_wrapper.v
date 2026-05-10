`timescale 1ns / 1ps

module sm4_axis_wrapper (
    input  wire        aclk,
    input  wire        aresetn,

    // CỔNG AXI4-LITE (Điều khiển)
    input  wire [5:0]  s_axi_awaddr,
    input  wire        s_axi_awvalid,
    output reg         s_axi_awready,
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output reg         s_axi_wready,
    output reg  [1:0]  s_axi_bresp,
    output reg         s_axi_bvalid,
    input  wire        s_axi_bready,
    
    input  wire [5:0]  s_axi_araddr,
    input  wire        s_axi_arvalid,
    output reg         s_axi_arready,
    output reg  [31:0] s_axi_rdata,
    output reg  [1:0]  s_axi_rresp,
    output reg         s_axi_rvalid,
    input  wire        s_axi_rready,

    // CỔNG AXI4-STREAM (Dữ liệu)
    input  wire [127:0] s_axis_tdata,
    input  wire         s_axis_tvalid,
    input  wire         s_axis_tlast,
    output wire         s_axis_tready,
    
    output wire [127:0] m_axis_tdata,
    output wire         m_axis_tvalid,
    output wire         m_axis_tlast,
    input  wire         m_axis_tready
);

    // =========================================================================
    // CÁC THANH GHI ĐIỀU KHIỂN
    // =========================================================================
    reg [31:0] reg_ctrl;
    reg [31:0] reg_key0, reg_key1, reg_key2, reg_key3;
    wire       key_exp_done_pulse; // Pulse 1 cycle từ SM4 core

    // FIX #2: Sticky latch cho key_exp_done
    // Giữ trạng thái "đã xong" để PS đọc được qua polling/interrupt.
    // Tự xóa khi PS ghi key mới (reg_ctrl[1] = 1).
    reg key_exp_done_latch;
    always @(posedge aclk) begin
        if (!aresetn)
            key_exp_done_latch <= 1'b0;
        else if (key_exp_done_pulse)
            key_exp_done_latch <= 1'b1;
        else if (reg_ctrl[1])   // Clear khi bắt đầu key expansion mới
            key_exp_done_latch <= 1'b0;
    end

    // =========================================================================
    // AXI-LITE WRITE
    // FIX #4: Latch riêng hai kênh AW và W để xử lý đúng AXI spec
    // (awvalid và wvalid có thể đến không đồng thời)
    // =========================================================================
    reg aw_done;
    reg w_done;
    reg [5:0] aw_addr_latch;
    reg [31:0] w_data_latch;

    always @(posedge aclk) begin
        if (!aresetn) begin
            s_axi_awready  <= 1'b0;
            s_axi_wready   <= 1'b0;
            s_axi_bvalid   <= 1'b0;
            aw_done        <= 1'b0;
            w_done         <= 1'b0;
            aw_addr_latch  <= 6'b0;
            w_data_latch   <= 32'b0;
            reg_ctrl       <= 32'b0;
            reg_key0       <= 32'b0;
            reg_key1       <= 32'b0;
            reg_key2       <= 32'b0;
            reg_key3       <= 32'b0;
        end else begin

            // --- Bắt kênh Write Address ---
            if (s_axi_awvalid && !s_axi_awready && !aw_done) begin
                s_axi_awready <= 1'b1;
                aw_addr_latch <= s_axi_awaddr;
                aw_done       <= 1'b1;
            end else begin
                s_axi_awready <= 1'b0;
            end

            // --- Bắt kênh Write Data ---
            if (s_axi_wvalid && !s_axi_wready && !w_done) begin
                s_axi_wready <= 1'b1;
                w_data_latch <= s_axi_wdata;
                w_done       <= 1'b1;
            end else begin
                s_axi_wready <= 1'b0;
            end

            // --- Ghi thanh ghi khi cả hai kênh đã sẵn sàng ---
            if (aw_done && w_done) begin
                case (aw_addr_latch[5:2])
                    4'h0: reg_ctrl <= w_data_latch;
                    4'h2: reg_key0 <= w_data_latch;
                    4'h3: reg_key1 <= w_data_latch;
                    4'h4: reg_key2 <= w_data_latch;
                    4'h5: reg_key3 <= w_data_latch;
                    default: ;
                endcase
                aw_done      <= 1'b0;
                w_done       <= 1'b0;
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00; // OKAY
            end

            // --- Xóa bvalid sau khi master nhận ---
            if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end

            // Auto-clear bit trigger key_exp_start (reg_ctrl[1])
            if (reg_ctrl[1] == 1'b1) reg_ctrl[1] <= 1'b0;
        end
    end

    // =========================================================================
    // AXI-LITE READ
    // =========================================================================
    always @(posedge aclk) begin
        if (!aresetn) begin
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rdata   <= 32'b0;
        end else begin
            if (s_axi_arvalid && !s_axi_arready) begin
                s_axi_arready <= 1'b1;
                s_axi_rvalid  <= 1'b1;
                s_axi_rresp   <= 2'b00;
                case (s_axi_araddr[5:2])
                    4'h0: s_axi_rdata <= reg_ctrl;
                    // FIX #2: Dùng latch thay vì pulse — PS đọc được đúng trạng thái
                    4'h1: s_axi_rdata <= {31'b0, key_exp_done_latch};
                    4'h2: s_axi_rdata <= reg_key0;
                    4'h3: s_axi_rdata <= reg_key1;
                    4'h4: s_axi_rdata <= reg_key2;
                    4'h5: s_axi_rdata <= reg_key3;
                    default: s_axi_rdata <= 32'b0;
                endcase
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid  <= 1'b0;
                s_axi_arready <= 1'b0;
            end
        end
    end

    // =========================================================================
    // PIPELINE CHO CỜ TLAST (TRỄ 32 NHỊP CLOCK)
    // SM4 pipeline: round 0 (combo) + 31 registers + 1 output reg = 32 cycles
    // =========================================================================
    reg [31:0] tlast_pipe;
    always @(posedge aclk) begin
        if (!aresetn)
            tlast_pipe <= 32'b0;
        else
            tlast_pipe <= {tlast_pipe[30:0], s_axis_tlast};
    end
    assign m_axis_tlast = tlast_pipe[31];

    // =========================================================================
    // KẾT NỐI VÀO LÕI SM4
    // =========================================================================
    wire [127:0] mkey         = {reg_key3, reg_key2, reg_key1, reg_key0};
    wire         enc_dec_sel  = reg_ctrl[0];
    wire         key_exp_start= reg_ctrl[1];

    // FIX #1: Chặn dữ liệu vào pipeline khi key expansion chưa hoàn tất
    // Tránh mã hóa với ikey[] toàn 0.
    assign s_axis_tready = m_axis_tready & key_exp_done_latch;

    sm4 sm4_core (
        .clk             (aclk),
        .rst_n           (aresetn),
        .key_exp_start   (key_exp_start),
        .enc_dec_sel     (enc_dec_sel),
        .mkey            (mkey),
        .key_exp_done    (key_exp_done_pulse),

        .sm4_in          (s_axis_tdata),
        .in_sync         (s_axis_tvalid & s_axis_tready),
        .sm4_out         (m_axis_tdata),
        .out_sync        (m_axis_tvalid)
    );

endmodule