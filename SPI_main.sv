module SPI_main (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        wrt,
    input  logic [15:0] wt_data,
    output logic        done,
    output wire  [15:0] rd_data,
    output logic        SS_n,
    output wire         SCLK,
    output wire         MOSI,
    input  logic        MISO
);

    typedef enum logic [1:0] {IDLE, FRONT, TRANSFER} state_t;
    state_t state, nxt_state;

    logic [3:0] SCLK_div, bit_cntr;
    logic [15:0] shft_reg;
    logic MISO_smpl;
    logic init, shft, ld_SCLK, set_done;
    wire smpl, shft_imm, done15;

    assign SCLK = SCLK_div[3];
    assign MOSI = shft_reg[15];
    assign rd_data = shft_reg;
    assign smpl = (SCLK_div == 4'h7);
    assign shft_imm = (SCLK_div == 4'hF);
    assign done15 = &bit_cntr;

    // Divide the system clock by 16.
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)
            SCLK_div <= 4'hB;
        else if (ld_SCLK)
            SCLK_div <= 4'hB;
        else
            SCLK_div <= SCLK_div + 1'b1;

    // Sample on SCLK rise, shift on SCLK fall.
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)
            MISO_smpl <= 1'b0;
        else if (smpl)
            MISO_smpl <= MISO;

    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)
            shft_reg <= 16'h0000;
        else if (init)
            shft_reg <= wt_data;
        else if (shft)
            shft_reg <= {shft_reg[14:0], MISO_smpl};

    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)
            bit_cntr <= 4'h0;
        else if (init)
            bit_cntr <= 4'h0;
        else if (shft)
            bit_cntr <= bit_cntr + 1'b1;

    // Register SS_n and keep done high until the next command.
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            SS_n <= 1'b1;
            done <= 1'b0;
        end else if (init) begin
            SS_n <= 1'b0;
            done <= 1'b0;
        end else if (set_done) begin
            SS_n <= 1'b1;
            done <= 1'b1;
        end

    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)
            state <= IDLE;
        else
            state <= nxt_state;

    always_comb begin
        nxt_state = state;
        init = 1'b0;
        shft = 1'b0;
        ld_SCLK = 1'b0;
        set_done = 1'b0;

        case (state)
            IDLE: begin
                ld_SCLK = 1'b1;
                if (wrt) begin
                    init = 1'b1;
                    nxt_state = FRONT;
                end
            end
            FRONT: begin
                // Keep the first bit on the first falling edge.
                if (shft_imm)
                    nxt_state = TRANSFER;
            end
            TRANSFER: begin
                if (shft_imm) begin
                    shft = 1'b1;
                    if (done15) begin
                        // Shift the last bit without another SCLK fall.
                        ld_SCLK = 1'b1;
                        set_done = 1'b1;
                        nxt_state = IDLE;
                    end
                end
            end
            default: begin
                ld_SCLK = 1'b1;
                nxt_state = IDLE;
            end
        endcase
    end

endmodule
