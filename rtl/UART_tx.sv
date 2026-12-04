module UART_tx(
    input clk,
    input rst_n,
    input trmt,
    input [7:0] tx_data,

    output logic tx_done,
    output logic TX
);

logic [12:0] baud_cnt;
logic [3:0] bit_cnt;
logic [8:0] tx_shft_reg;
logic finish;
logic shift;
logic transmitting;
logic load;

always@(posedge clk)begin
    casez({load,shift})
        2'b1? : bit_cnt <= 4'd0;
        2'b01 : bit_cnt <= bit_cnt+1'b1;
        2'b00 : bit_cnt <= bit_cnt;
        default : bit_cnt <= bit_cnt;
    endcase
end

assign finish = (bit_cnt == 4'd10);

always@(posedge clk)begin
    casez({load|shift,transmitting})
        2'b1? : baud_cnt <= 13'd0;
        2'b01 : baud_cnt <= baud_cnt+1'b1;
        2'b00 : baud_cnt <= baud_cnt;
        default : baud_cnt <= baud_cnt;
    endcase
end

assign shift = transmitting && (baud_cnt == 13'd5207);

always@(posedge clk or negedge rst_n)begin
    if(!rst_n)
        tx_shft_reg <= 9'h1FF;
    else begin
        casez({load,shift})
            2'b1? : tx_shft_reg <= {tx_data,1'b0};
            2'b01 : tx_shft_reg <= {1'b1,tx_shft_reg[8:1]};
            2'b00 : tx_shft_reg <= tx_shft_reg;
            default : tx_shft_reg <= 9'h1FF;
        endcase
    end
end

assign TX = tx_shft_reg[0];

typedef enum reg [1:0] {IDLE, TRANSMITTING} state_t;
state_t state,next_state;

always_ff@(posedge clk or negedge rst_n)begin
    if(!rst_n)
        state <= IDLE;
    else
        state <= next_state;
end

always_comb begin
    next_state = state;
    case(state)
        IDLE : begin
            if(trmt)
                next_state = TRANSMITTING;
        end
        TRANSMITTING : begin
            if(finish)
                next_state = IDLE;
        end
        default : next_state = IDLE;
    endcase
end

logic set_done;

always_comb begin
    load = 1'b0;
    transmitting = 1'b0;
    set_done = 1'b0;
    case(state)
        IDLE : begin
            if(trmt)
                load = 1'b1;
        end
        TRANSMITTING : begin
            transmitting = 1'b1;
            if(finish)
                set_done = 1'b1;
        end
        default : ;
    endcase
end

always_ff@(posedge clk or negedge rst_n)begin
    if(!rst_n)
        tx_done <= 1'b0;
    else if(load)
        tx_done <= 1'b0;
    else if(set_done)
        tx_done <= 1'b1;
end

endmodule