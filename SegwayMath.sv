module SegwayMath (
    input logic clk,
    input logic rst_n,
    input  logic signed [11:0] PID_cntrl,
    input  logic        [7:0]  ss_tmr,
    input  logic        [11:0] steer_pot,
    input  logic               en_steer,
    input  logic               pwr_up,
    output logic signed [11:0] lft_spd,
    output logic signed [11:0] rght_spd,
    output logic               too_fast
);

    localparam logic signed [12:0] MIN_DUTY = 13'h0A8;
    localparam logic signed [6:0]  LOW_TORQUE_BAND = 7'h2A;
    localparam logic signed [3:0]  GAIN_MULT = 4'h4;

    logic signed [20:0] soft_mult;
    logic signed [11:0] PID_ss;

    logic        [11:0] steer_pot_sat;
    logic signed [12:0] steer_centered;
    logic signed [14:0] steer_mult3;
    logic signed [12:0] steer_scaled;
    logic signed [12:0] PID_ss_ext;
    logic signed [12:0] PID_ss_pipe, steer_pipe;
    logic en_steer_pipe;
    logic signed [12:0] steer_active;

    logic signed [12:0] lft_torque;
    logic signed [12:0] rght_torque;

    logic signed [12:0] lft_torque_pipe, rght_torque_pipe;

    logic signed [12:0] lft_torque_comp;
    logic signed [12:0] rght_torque_comp;

    logic signed [12:0] lft_shaped;
    logic signed [12:0] rght_shaped;

    always_comb begin

        // soft start
        soft_mult = $signed(PID_cntrl) * $signed({1'b0, ss_tmr});
        PID_ss = soft_mult >>> 8;

        // limit steer pot
        if (steer_pot < 12'h200)
            steer_pot_sat = 12'h200;
        else if (steer_pot > 12'hE00)
            steer_pot_sat = 12'hE00;
        else
            steer_pot_sat = steer_pot;

        // steering value
        steer_centered = $signed({1'b0, steer_pot_sat}) - $signed(13'h07FF);
        steer_mult3 = $signed({{2{steer_centered[12]}}, steer_centered}) * 15'sd3;
        steer_scaled = steer_mult3 >>> 4;

        PID_ss_ext = {PID_ss[11], PID_ss};

    end

    // Separate soft-start multiplication from torque add/subtract.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            PID_ss_pipe <= 13'sd0;
            steer_pipe <= 13'sd0;
            en_steer_pipe <= 1'b0;
        end else if (!pwr_up) begin
            PID_ss_pipe <= 13'sd0;
            steer_pipe <= 13'sd0;
            en_steer_pipe <= 1'b0;
        end else begin
            PID_ss_pipe <= PID_ss_ext;
            steer_pipe <= steer_scaled;
            en_steer_pipe <= en_steer;
        end
    end

    // Gate the steering operand before the arithmetic.
    // Both motor paths share the same gated steering value.
    assign steer_active = en_steer_pipe ? steer_pipe : 13'sd0;
    assign lft_torque = PID_ss_pipe + steer_active;
    assign rght_torque = PID_ss_pipe - steer_active;

    // Pipeline Optimization: separate long combinational logic in calculation.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lft_torque_pipe  <= 13'sd0;
            rght_torque_pipe <= 13'sd0;
        end else if (!pwr_up) begin
            lft_torque_pipe  <= 13'sd0;
            rght_torque_pipe <= 13'sd0;
        end else begin
            lft_torque_pipe  <= lft_torque;
            rght_torque_pipe <= rght_torque;
        end
    end

    always_comb begin
        // left shaping
        if (lft_torque_pipe[12])
            lft_torque_comp = lft_torque_pipe - MIN_DUTY;
        else
            lft_torque_comp = lft_torque_pipe + MIN_DUTY;

        if ((lft_torque_pipe > -LOW_TORQUE_BAND) &&
            (lft_torque_pipe < LOW_TORQUE_BAND))
            lft_shaped = lft_torque_pipe * $signed(GAIN_MULT);
        else
            lft_shaped = lft_torque_comp;

        // right shaping
        if (rght_torque_pipe[12])
            rght_torque_comp = rght_torque_pipe - MIN_DUTY;
        else
            rght_torque_comp = rght_torque_pipe + MIN_DUTY;

        if ((rght_torque_pipe > -LOW_TORQUE_BAND) &&
            (rght_torque_pipe < LOW_TORQUE_BAND))
            rght_shaped = rght_torque_pipe * $signed(GAIN_MULT);
        else
            rght_shaped = rght_torque_comp;

        // power off
        if (!pwr_up) begin
            lft_shaped = 13'sd0;
            rght_shaped = 13'sd0;
        end

        // 13-bit to 12-bit saturation
        if (!lft_shaped[12] && lft_shaped[11])
            lft_spd = 12'sh7FF;
        else if (lft_shaped[12] && !lft_shaped[11])
            lft_spd = 12'sh800;
        else
            lft_spd = lft_shaped[11:0];

        if (!rght_shaped[12] && rght_shaped[11])
            rght_spd = 12'sh7FF;
        else if (rght_shaped[12] && !rght_shaped[11])
            rght_spd = 12'sh800;
        else
            rght_spd = rght_shaped[11:0];

        // over speed
        if ((lft_spd > $signed(12'd1536)) ||
            (rght_spd > $signed(12'd1536)))
            too_fast = 1'b1;
        else
            too_fast = 1'b0;

    end

endmodule
