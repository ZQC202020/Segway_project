// Controls power from UART G/S commands and rider presence.
module Auth_blk (
    input  logic clk,
    input  logic rst_n,
    input  logic RX,
    input  logic rider_off,
    output logic pwr_up
);

    logic [7:0] rx_data;
    logic rx_rdy, clr_rx_rdy;
    logic received_G, received_S;

    typedef enum logic [1:0] {OFF, ON, WAIT_OFF} state_t;
    state_t state, nxt_state;

    UART_rx iUART_rx (
        .clk(clk),
        .rst_n(rst_n),
        .RX(RX),
        .clr_rdy(clr_rx_rdy),
        .rx_data(rx_data),
        .rdy(rx_rdy)
    );

    // Only act on a complete byte; clear rdy after the FSM consumes it.
    assign received_G = rx_rdy && (rx_data == 8'h47);
    assign received_S = rx_rdy && (rx_data == 8'h53);
    assign clr_rx_rdy = rx_rdy;

    // State register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= OFF;
        else
            state <= nxt_state;
    end

    // Keep power on after S until the rider leaves.
    // A new G cancels a pending shutdown.
    always_comb begin
        nxt_state = state;
        pwr_up = 1'b0;

        case (state)
            OFF: begin
                if (received_G)
                    nxt_state = ON;
            end

            ON: begin
                pwr_up = 1'b1;
                if (received_S) begin
                    if (rider_off)
                        nxt_state = OFF;
                    else
                        nxt_state = WAIT_OFF;
                end
            end

            WAIT_OFF: begin
                pwr_up = 1'b1;
                if (received_G)
                    nxt_state = ON;
                else if (rider_off)
                    nxt_state = OFF;
            end

            default: nxt_state = OFF;
        endcase
    end

endmodule