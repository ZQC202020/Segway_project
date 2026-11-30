module PID #(parameter fast_sim = 1'b1)
(clk, rst_n, vld, ptch, ptch_rt, pwr_up, rider_off, PID_cntrl, ss_tmr);

input clk;
input rst_n;
input vld;
input signed [15:0] ptch;
input signed [15:0] ptch_rt;
input pwr_up;
input rider_off;
output signed [11:0] PID_cntrl;
output [7:0] ss_tmr;

// P coefficient
localparam signed [4:0] P_COEFF = 5'h09;

wire signed [9:0] ptch_err_sat;
wire signed [14:0] P_term;

// saturate pitch
assign ptch_err_sat = (~ptch[15] & |ptch[14:9]) ? 10'sh1FF :
                      ( ptch[15] & ~&ptch[14:9]) ? 10'sh200 : ptch[9:0];

assign P_term = ptch_err_sat * P_COEFF;

reg signed [17:0] integrator;
wire signed [17:0] ptch_err_ext;
wire signed [17:0] integrator_sum;
wire integrator_overflow;

assign ptch_err_ext = {{8{ptch_err_sat[9]}}, ptch_err_sat};
assign integrator_sum = integrator + ptch_err_ext;

assign integrator_overflow = (integrator[17] == ptch_err_ext[17]) &&
                             (integrator_sum[17] != integrator[17]);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        integrator <= 18'sd0;
    else if (rider_off)
        integrator <= 18'sd0;
    else if (vld && !integrator_overflow)
        integrator <= integrator_sum;
end

wire signed [14:0] I_term;

// use a larger I term during simulation
generate
    if (fast_sim) begin : fast_integrator
        assign I_term = (!integrator[17] && |integrator[16:15]) ? 15'sh3FFF :
                        ( integrator[17] && ~&integrator[16:15]) ? 15'sh4000 :
                                                                   integrator[15:1];
    end
    else begin : normal_integrator
        assign I_term = {{3{integrator[17]}}, integrator[17:6]};
    end
endgenerate

wire signed [12:0] ptch_rt_div64;
wire signed [12:0] D_term;

assign ptch_rt_div64 = {{3{ptch_rt[15]}}, ptch_rt[15:6]};
assign D_term = -ptch_rt_div64;

wire signed [15:0] P_term_ext;
wire signed [15:0] I_term_ext;
wire signed [15:0] D_term_ext;
wire signed [15:0] sum;

assign P_term_ext = {{1{P_term[14]}}, P_term};
assign I_term_ext = {{1{I_term[14]}}, I_term};
assign D_term_ext = {{3{D_term[12]}}, D_term};

assign sum = P_term_ext + I_term_ext + D_term_ext;

assign PID_cntrl = (~sum[15] & |sum[14:11]) ? 12'sh7FF :
                   ( sum[15] & ~&sum[14:11]) ? 12'sh800 : sum[11:0];

reg [26:0] long_tmr;
wire [26:0] tmr_step;

generate
    if (fast_sim) begin : fast_timer
        assign tmr_step = 27'd256;
    end
    else begin : normal_timer
        assign tmr_step = 27'd1;
    end
endgenerate

// soft start timer
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        long_tmr <= 27'h0000000;
    else if (!pwr_up)
        long_tmr <= 27'h0000000;
    else if (!(&long_tmr[26:19]))
        long_tmr <= long_tmr + tmr_step;
end

assign ss_tmr = long_tmr[26:19];

endmodule
