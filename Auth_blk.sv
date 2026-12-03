module auth_SM(
    input  logic clk,
    input  logic rst_n,
    input  logic rx_rdy,
    input  logic [7:0] rx_data,
    input  logic rider_off,
    output logic pwr_up
);
    // define the states
    typedef enum logic [1:0] {
        IDLE, 
        ACTIVE, 
        WAIT_OFF
    } state_t;

    state_t state, next_state;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end
        else begin
            state <= next_state;
        end
    end

    always_comb begin
        next_state = state;
        case (state)
            IDLE: begin
                if (rx_rdy && rx_data == 8'h47) 
                    next_state = ACTIVE;
            end
            ACTIVE: begin
                if (rx_rdy && rx_data == 8'h53) begin
                    if (rider_off) 
                        next_state = IDLE;
                    else           
                        next_state = WAIT_OFF;
                end
            end
            WAIT_OFF: begin
                if (rider_off) 
                    next_state = IDLE;
                else if (rx_rdy && rx_data == 8'h47) 
                    next_state = ACTIVE;
            end
            default: next_state = IDLE;
        endcase
    end

    assign pwr_up = (state != IDLE);
endmodule

// Authentication block.
module Auth_blk (
    input  logic clk,
    input  logic rst_n,
    input  logic RX,
    input  logic rider_off,
    output logic pwr_up
);
    logic [7:0] rx_data;
    logic rx_rdy;
    logic clr_rx_rdy;

    UART_rx u_rx (
        .clk(clk), 
        .rst_n(rst_n), 
        .RX(RX),
        .rx_data(rx_data), 
        .rdy(rx_rdy), 
        .clr_rdy(clr_rx_rdy)
    );
    
    // Clear the ready flag 
    assign clr_rx_rdy = rx_rdy;

    auth_SM u_sm (
        .clk(clk),
        .rst_n(rst_n),
        .rx_rdy(rx_rdy),
        .rx_data(rx_data),
        .rider_off(rider_off),
        .pwr_up(pwr_up)
    );

    

    
endmodule

