`timescale 1ns / 1ps

module tb_sm4;

    // --- Khai báo tín hiệu ---
    reg          clk;
    reg          rst_n;
    
    reg          key_exp_start;
    reg          enc_dec_sel;
    reg  [127:0] mkey;
    wire         key_exp_done;
    
    reg  [127:0] sm4_in;
    reg          in_sync;
    wire [127:0] sm4_out;
    wire         out_sync;

    // --- Khai báo Mảng Test Vectors ---
    localparam NUM_TESTS = 4;
    reg [127:0] test_pt [0:NUM_TESTS-1];
    reg [127:0] test_ct [0:NUM_TESTS-1];
    localparam TEST_KEY = 128'h0123456789abcdeffedcba9876543210;

    // --- Khởi tạo Module Top ---
    sm4 uut (
        .clk             (clk),
        .rst_n           (rst_n),
        .key_exp_start   (key_exp_start),
        .enc_dec_sel     (enc_dec_sel),
        .mkey            (mkey),
        .sm4_in          (sm4_in),
        .in_sync         (in_sync),
        .key_exp_done    (key_exp_done),
        .sm4_out         (sm4_out),
        .out_sync        (out_sync)
    );

    // --- Tạo xung Clock (Chu kỳ 10ns -> 100MHz) ---
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // =========================================================
    // KHỐI WATCHDOG TIMER (CHỐNG TREO MÁY)
    // =========================================================
    initial begin
        #5000;
        $display("==================================================");
        $display(" [LỖI FATAL] TIMEOUT! MẠCH BỊ TREO HOẶC FSM KẸT.");
        $display("==================================================");
        $finish;
    end

    // Biến chạy cho vòng lặp
    integer i, j;

    // =========================================================
    // KHỐI 1: BƠM DỮ LIỆU VÀO ĐƯỜNG ỐNG (DRIVER)
    // =========================================================
    initial begin
        // Nạp dữ liệu Test 
        test_pt[0] = 128'h0123456789abcdeffedcba9876543210; test_ct[0] = 128'h681edf34d206965e86b3e94f536e4246;
        test_pt[1] = 128'h9f3a7c2d5b8e1a40c6d92f7e31ab5c08; test_ct[1] = 128'h09f52905937b1b19884160dae0682c7a;
        test_pt[2] = 128'h4d71e8c2a9f0365b1c2d8a7e93bf40d6; test_ct[2] = 128'h10c8c45c356518223bb21d3934c74c51;
        test_pt[3] = 128'hb83c5e91a2f74d6c08e1ab3f9d62c475; test_ct[3] = 128'h3b1e212c8b5209ef7984c89e4d066841;

        // Khởi tạo trạng thái ban đầu
        rst_n         = 0;
        key_exp_start = 0;
        enc_dec_sel   = 0;
        mkey          = 128'b0;
        sm4_in        = 128'b0;
        in_sync       = 0;

        // Thả Reset ở vị trí an toàn
        #22 rst_n = 1; 

        $display("==================================================");
        $display(" BẮT ĐẦU TEST PIPELINE MÃ HÓA (4 BLOCKS LIÊN TỤC)");
        $display("==================================================");

        // 1. Kích hoạt Mở rộng khóa
        @(negedge clk);
        mkey          = TEST_KEY;
        enc_dec_sel   = 0;
        key_exp_start = 1;
        @(negedge clk);
        key_exp_start = 0;

        // Chờ thiết lập khóa xong
        wait (key_exp_done == 1'b1);
        @(negedge clk);
        $display("-> [OK] Mo rong khoa xong. Bat dau bom du lieu vao Pipeline...");

        // 2. Bơm liên tục 4 block Plaintext vào ống
        for (i = 0; i < NUM_TESTS; i = i + 1) begin
            @(negedge clk);
            sm4_in  = test_pt[i];
            in_sync = 1;
            $display("   [IN]  Dang day Plaintext [%0d] vao mach...", i);
        end
        
        // Ngừng bơm
        @(negedge clk);
        in_sync = 0; 
        sm4_in  = 128'b0;
    end

    // =========================================================
    // KHỐI 2: HỨNG DỮ LIỆU TỪ ĐẦU RA (MONITOR) 
    // Đã gỡ bỏ cờ ảo d1, chộp trực tiếp out_sync cực chuẩn
    // =========================================================
    initial begin
        j = 0;
        
        forever begin
            @(posedge clk);
            #1; // Lùi 1ns để đọc kết quả sau sườn clock (tránh Race Condition)
            
            if (out_sync == 1'b1) begin
                if (sm4_out == test_ct[j])
                    $display("-> [PASS] Block Ciphertext [%0d] CHINH XAC: %h", j, sm4_out);
                else
                    $display("-> [FAIL] Block Ciphertext [%0d] SAI. Ket qua: %h, Mong muon: %h", j, sm4_out, test_ct[j]);
                
                j = j + 1;
                
                // Đủ 4 khối là hoàn thành
                if (j == NUM_TESTS) begin
                    $display("==================================================");
                    $display(" HOÀN TẤT TEST PIPELINE (THROUGHPUT: 1 BLOCK/CLOCK)");
                    $display("==================================================");
                    $finish;
                end
            end
        end
    end

endmodule