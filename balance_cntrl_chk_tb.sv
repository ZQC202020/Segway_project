`timescale 1ns/1ps

// Testbench for the synthesized balance controller.

module balance_cntrl_chk_tb;

    // Parameters
    parameter CLK_PERIOD = 10; // Clock period in time units

    // Inputs
    logic clk;
    logic rst_n;
    logic vld;
    logic signed [15:0] ptch;
    logic signed [15:0] ptch_rt;
    logic pwr_up;
    logic rider_off;
    logic [11:0] steer_pot;
    logic en_steer;
    int error_count = 0;

    // Outputs
    wire signed [11:0] lft_spd;
    wire signed [11:0] rght_spd;
    wire too_fast;

    // Instantiate the Unit Under Test (UUT)
    balance_cntrl uut (
        .clk(clk),
        .rst_n(rst_n),
        .vld(vld),
        .ptch(ptch),
        .ptch_rt(ptch_rt),
        .pwr_up(pwr_up),
        .rider_off(rider_off),
        .steer_pot(steer_pot),
        .en_steer(en_steer),
        .lft_spd(lft_spd),
        .rght_spd(rght_spd),
        .too_fast(too_fast)
    );
//read from hex files for input and expected output data
// a memory hold 1500 49-bit vectors, and another hold 1500 25-bit vectors.

    logic [48:0] input_data_mem [0:1499]; // Memory for 49-bit input vectors
    logic [24:0] expected_output_mem [0:1499]; // Memory for 25-bit expected output vectors

    initial begin
        $readmemh("balance_cntrl_stim.hex", input_data_mem);
        $readmemh("balance_cntrl_resp.hex", expected_output_mem);
    end

    //Start clk at 0 and toggle it every #5 time units
    always begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // Test sequence
    initial begin
        // Initialize Inputs
        rst_n = 1'b0;
        vld = 1'b0;
        ptch = 16'sd0;
        ptch_rt = 16'sd0;
        pwr_up = 1'b0;
        rider_off = 1'b0;
        steer_pot = 12'd0;
        en_steer = 1'b0;
        // HW5 vectors let the soft-start timer run normally.
        // force uut.ss_tmr = 8'hFF;
        repeat (2) @(posedge clk);
        // Use a for loop to go over 1500 entries, assigning 1 entry of the stim memory as the
        // vectors that drive the DUT input
        for (int i = 0; i < 1500; i = i + 1) begin
            @(negedge clk);
            // Assign input vectors from memory
            en_steer = input_data_mem[i][0];
            steer_pot = input_data_mem[i][12:1];
            rider_off = input_data_mem[i][13];
            pwr_up = input_data_mem[i][14];
            ptch_rt = input_data_mem[i][30:15];
            ptch = input_data_mem[i][46:31];
            vld = input_data_mem[i][47];
            rst_n = input_data_mem[i][48];
            @(posedge clk);
            #4; // Let the gate outputs settle before comparing.
            if (i % 100 == 0)
                $display("Progress: %0d / 1500", i);

            if ({lft_spd, rght_spd, too_fast} !== expected_output_mem[i]) begin
                error_count++;
                $display("ERROR: At time %t, test %0d", $time, i);
                $display("Expected: %h, Actual: %h", expected_output_mem[i],
                         {lft_spd, rght_spd, too_fast});
            end
        end
        $display("All 1500 vectors checked!");

        if (error_count == 0)
            $display("All tests passed! YAHOO!!!");
        else
            $display("Total errors = %0d", error_count);

        $finish;
    end
endmodule
