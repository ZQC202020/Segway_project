module A2D_intf (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        nxt,
    output logic [11:0] lft_ld,
    output logic [11:0] rght_ld,
    output logic [11:0] steer_pot,
    output logic [11:0] batt,
    output wire         SS_n,
    output wire         SCLK,
    output wire         MOSI,
    input  wire         MISO
);

    typedef enum logic [1:0] {
        IDLE, WAIT_FIRST, START_SECOND, WAIT_SECOND
    } state_t;
    state_t state, next_state;

    logic [1:0] channel_index;
    logic [2:0] channel;
    logic wrt, update;
    wire done;
    wire [15:0] wt_data, rd_data;

    // Round robin index -> ADC channel.
    always_comb begin
        case (channel_index)
            2'd0: channel = 3'd0;
            2'd1: channel = 3'd4;
            2'd2: channel = 3'd5;
            2'd3: channel = 3'd6;
            default: channel = 3'd0;
        endcase
    end

    // The second command is ignored by the supplied ADC model.
    assign wt_data = {2'b00, channel, 11'h000};

    SPI_main iSPI (
        .clk(clk), .rst_n(rst_n), .wrt(wrt),
        .wt_data(wt_data), .done(done), .rd_data(rd_data),
        .SS_n(SS_n), .SCLK(SCLK), .MOSI(MOSI), .MISO(MISO)
    );

    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)
            state <= IDLE;
        else
            state <= next_state;

    // Only the selected holding register changes after the second transfer.
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            channel_index <= 2'd0;
            lft_ld        <= 12'h000;
            rght_ld       <= 12'h000;
            steer_pot     <= 12'h000;
            batt          <= 12'h000;
        end else if (update) begin
            case (channel_index)
                2'd0: lft_ld    <= rd_data[11:0];
                2'd1: rght_ld   <= rd_data[11:0];
                2'd2: steer_pot <= rd_data[11:0];
                2'd3: batt      <= rd_data[11:0];
            endcase
            channel_index <= channel_index + 1'b1;
        end

    always_comb begin
        next_state = state;
        wrt = 1'b0;
        update = 1'b0;

        case (state)
            IDLE: begin
                if (nxt) begin
                    wrt = 1'b1;
                    next_state = WAIT_FIRST;
                end
            end

            WAIT_FIRST: begin
                if (done)
                    next_state = START_SECOND;
            end

            START_SECOND: begin
                wrt = 1'b1;
                next_state = WAIT_SECOND;
            end

            WAIT_SECOND: begin
                if (done) begin
                    update = 1'b1;
                    next_state = IDLE;
                end
            end

            default: next_state = IDLE;
        endcase
    end

endmodule
