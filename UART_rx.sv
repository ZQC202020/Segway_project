module UART_rx (
    input  logic clk,
    input  logic rst_n,
    input  logic RX,
    input  logic clr_rdy,
    output logic [7:0] rx_data,
    output logic rdy
);
    // Localparam constants for baud-rate
    localparam int BAUD_CNT  = 5208;
    localparam int HALF_BAUD = 2604;

    // Enum states
    typedef enum logic [1:0] {
        IDLE,
        START,
        RECEIVE
    } state_t;

    state_t state;
    state_t next_state;

    logic start;
    logic receiving;
    logic finished;
    logic shift;
    logic set_rdy;
    logic [12:0] baud_cnt;
    logic [3:0]  bit_cnt;
    logic [8:0] rx_shft_reg;
    logic RX_ff1;
    logic RX_ff2;

    always_ff @(posedge clk, negedge rst_n) begin
        if (!rst_n) begin
            RX_ff1 <= 1'b1;
            RX_ff2 <= 1'b1;
        end
        else begin
            RX_ff1 <= RX;
            RX_ff2 <= RX_ff1;
        end
    end

    always_ff @(posedge clk, negedge rst_n) begin
        if (!rst_n)
            state <= IDLE;
        else
            state <= next_state;
    end

    always_comb begin

        next_state = state;

        case (state)

            IDLE: begin
                if (!RX_ff2)
                    next_state = START;
            end

            START: begin
                next_state = RECEIVE;
            end

            RECEIVE: begin
                if (finished)
                    next_state = IDLE;
            end

            default: begin
                next_state = IDLE;
            end

        endcase
    end

    always_comb begin

        start     = 1'b0;
        receiving = 1'b0;

        case (state)

            START:
                start = 1'b1;

            RECEIVE:
                receiving = 1'b1;

            default: begin
                start     = 1'b0;
                receiving = 1'b0;
            end

        endcase
    end


    // Baud counter
    always_ff @(posedge clk, negedge rst_n) begin

        if (!rst_n) begin
            baud_cnt <= 13'd0;
        end

        else if (start) begin
            baud_cnt <= HALF_BAUD - 1;
        end

        else if (receiving) begin

            if (baud_cnt == 0)
                baud_cnt <= BAUD_CNT - 1;
            else
                baud_cnt <= baud_cnt - 1'b1;

        end

    end

    assign shift = receiving && (baud_cnt == 0);

    // Bit counter
    always_ff @(posedge clk, negedge rst_n) begin

        if (!rst_n)
            bit_cnt <= 4'd0;

        else if (start)
            bit_cnt <= 4'd0;

        else if (shift)
            bit_cnt <= bit_cnt + 1'b1;

    end

    assign finished = shift && (bit_cnt == 4'd9);

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n)
            rx_shft_reg <= 9'd0;

        else if (shift)
            rx_shft_reg <= {RX_ff2, rx_shft_reg[8:1]};

    end

    assign rx_data = rx_shft_reg[7:0];
    assign set_rdy = finished;

    always_ff @(posedge clk, negedge rst_n) begin

        if (!rst_n)
            rdy <= 1'b0;

        else if (start)
            rdy <= 1'b0;

        else if (clr_rdy)
            rdy <= 1'b0;

        else if (set_rdy)
            rdy <= 1'b1;

    end

endmodule