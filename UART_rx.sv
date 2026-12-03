// Receives 9600-baud, 8N1 UART frames using a 50 MHz clock.
module UART_rx (
    input  logic clk,
    input  logic rst_n,
    input  logic RX,
    input  logic clr_rdy,
    output logic [7:0] rx_data,
    output logic rdy
);

    // One bit is eight 651-clock ticks. Half a bit is four ticks.
    localparam logic [9:0] TICK_RELOAD = 10'd650;
    localparam logic [2:0] HALF_PHASE = 3'd3;

    typedef enum logic {IDLE, RECEIVE} state_t;
    state_t state, nxt_state;

    logic rx_meta, rx_sync;
    logic [8:0] rx_shft_reg;
    logic [9:0] tick_cnt;
    logic [2:0] phase_cnt;
    logic [3:0] bit_cnt;
    logic start, receiving, shift, set_rdy;
    logic tick, sample_due;

    // RX is asynchronous. Two flops reduce metastability risk before use.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
        end else begin
            rx_meta <= RX;
            rx_sync <= rx_meta;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= IDLE;
        else
            state <= nxt_state;
    end

    assign tick = (tick_cnt == 10'd0);
    assign sample_due = tick && (phase_cnt == 3'd0);

    // Prime the timers in IDLE, including the edge that accepts a start.
    // Four ticks reach the start-bit center; later samples use eight ticks.
    always_ff @(posedge clk) begin
        if (!receiving || tick)
            tick_cnt <= TICK_RELOAD;
        else
            tick_cnt <= tick_cnt - 1'b1;

        if (!receiving)
            phase_cnt <= HALF_PHASE;
        else if (tick)
            phase_cnt <= phase_cnt - 1'b1;  // 0 wraps back to 7.
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            bit_cnt <= 4'd0;
        else if (start)
            bit_cnt <= 4'd0;
        else if (shift)
            bit_cnt <= bit_cnt + 1'b1;
    end

    // After ten samples, the start bit falls out and bits [7:0] hold the byte.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_shft_reg <= 9'h1FF;
        else if (shift)
            rx_shft_reg <= {rx_sync, rx_shft_reg[8:1]};
    end

    assign rx_data = rx_shft_reg[7:0];

    // Keep rdy high until the consumer clears it or the next frame starts.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rdy <= 1'b0;
        else if (start || clr_rdy)
            rdy <= 1'b0;
        else if (set_rdy)
            rdy <= 1'b1;
    end

    always_comb begin
        nxt_state = state;
        start = 1'b0;
        receiving = 1'b0;
        shift = 1'b0;
        set_rdy = 1'b0;

        case (state)
            IDLE: begin
                if (!rx_sync) begin
                    start = 1'b1;
                    nxt_state = RECEIVE;
                end
            end

            RECEIVE: begin
                receiving = 1'b1;
                if (sample_due) begin
                    shift = 1'b1;
                    if (bit_cnt == 4'd9) begin
                        set_rdy = 1'b1;
                        nxt_state = IDLE;
                    end
                end
            end

            default: nxt_state = IDLE;
        endcase
    end

endmodule
