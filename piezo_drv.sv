`timescale 1ns/1ps

module piezo_drv #(
    parameter bit fast_sim = 1'b1
) (
    input  logic clk,
    input  logic rst_n,
    input  logic en_steer,
    input  logic too_fast,
    input  logic batt_low,
    output logic piezo,
    output logic piezo_n
);

    localparam int CLK_HZ = 50_000_000;
    localparam int SIM_DIV = fast_sim ? 64 : 1;

    localparam int REPEAT_CYCLES = 3 * CLK_HZ / SIM_DIV;
    localparam int SHORT_CYCLES  = (2**22) / SIM_DIV;
    localparam int BEAT_CYCLES   = (2**23) / SIM_DIV;
    localparam int LONG_CYCLES   = (2**24) / SIM_DIV;

    // Round each half-period to the nearest clock.
    localparam int G6_HALF = (CLK_HZ + 1568 * SIM_DIV) / (2 * 1568 * SIM_DIV);
    localparam int C7_HALF = (CLK_HZ + 2093 * SIM_DIV) / (2 * 2093 * SIM_DIV);
    localparam int E7_HALF = (CLK_HZ + 2637 * SIM_DIV) / (2 * 2637 * SIM_DIV);
    localparam int G7_HALF = (CLK_HZ + 3136 * SIM_DIV) / (2 * 3136 * SIM_DIV);

    localparam int REPEAT_W = $clog2(REPEAT_CYCLES);
    localparam int NOTE_W   = $clog2(LONG_CYCLES);
    localparam int TONE_W   = $clog2(G6_HALF);
    localparam logic [REPEAT_W-1:0] REPEAT_LAST = REPEAT_W'(REPEAT_CYCLES - 1);

    typedef enum logic [1:0] {
        IDLE, PLAY_NORMAL, PLAY_LOW, PLAY_FAST
    } state_t;

    state_t state, next_state;

    logic [REPEAT_W-1:0] repeat_count;
    logic [NOTE_W-1:0] note_count, note_last;
    logic [TONE_W-1:0] tone_count, tone_last;
    logic [2:0] note_idx, score_idx, final_idx;
    logic tone, playing, note_done, tune_done;
    logic periodic_request, repeat_ready, start_periodic;

    assign periodic_request = en_steer || batt_low;
    assign repeat_ready = (repeat_count == REPEAT_LAST);
    assign start_periodic = (state == IDLE) &&
                            ((next_state == PLAY_NORMAL) || (next_state == PLAY_LOW));

    assign playing = (state != IDLE);
    assign note_done = (note_count == note_last);
    assign final_idx = (state == PLAY_FAST) ? 3'd2 : 3'd5;
    assign tune_done = note_done && (note_idx == final_idx);

    // Reverse both the pitches and their durations for low battery.
    assign score_idx = (state == PLAY_LOW) ? (3'd5 - note_idx) : note_idx;

    always_comb begin
        case (score_idx)
            3'd1: begin  // C7
                tone_last = TONE_W'(C7_HALF - 1);
                note_last = NOTE_W'(BEAT_CYCLES - 1);
            end
            3'd2: begin  // E7
                tone_last = TONE_W'(E7_HALF - 1);
                note_last = NOTE_W'(BEAT_CYCLES - 1);
            end
            3'd3: begin  // G7
                tone_last = TONE_W'(G7_HALF - 1);
                note_last = NOTE_W'(BEAT_CYCLES + SHORT_CYCLES - 1);
            end
            3'd4: begin  // E7
                tone_last = TONE_W'(E7_HALF - 1);
                note_last = NOTE_W'(SHORT_CYCLES - 1);
            end
            3'd5: begin  // G7
                tone_last = TONE_W'(G7_HALF - 1);
                note_last = NOTE_W'(LONG_CYCLES - 1);
            end
            default: begin  // G6 at index 0
                tone_last = TONE_W'(G6_HALF - 1);
                note_last = NOTE_W'(BEAT_CYCLES - 1);
            end
        endcase
    end

    always_comb begin
        next_state = state;
        if (too_fast) begin
            next_state = PLAY_FAST;
        end else if (!periodic_request) begin
            next_state = IDLE;
        end else begin
            case (state)
                IDLE: begin
                    if (repeat_ready) begin
                        if (batt_low)
                            next_state = PLAY_LOW;
                        else
                            next_state = PLAY_NORMAL;
                    end
                end
                PLAY_NORMAL, PLAY_LOW: begin
                    if (tune_done)
                        next_state = IDLE;
                end
                default: next_state = IDLE;
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= IDLE;
        else
            state <= next_state;
    end

    // Count from the start of one fanfare to the start of the next.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            repeat_count <= REPEAT_LAST;
        else if (too_fast || !periodic_request)
            repeat_count <= REPEAT_LAST;
        else if (start_periodic)
            repeat_count <= '0;
        else if (!repeat_ready)
            repeat_count <= repeat_count + 1'b1;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            note_idx   <= '0;
            note_count <= '0;
            tone_count <= '0;
            tone       <= 1'b0;
        end else if (!playing || state != next_state) begin
            note_idx   <= '0;
            note_count <= '0;
            tone_count <= '0;
            tone       <= 1'b0;
        end else if (note_done) begin
            if (tune_done)
                note_idx <= '0;
            else
                note_idx <= note_idx + 1'b1;

            note_count <= '0;
            tone_count <= '0;
            tone       <= 1'b0;
        end else begin
            note_count <= note_count + 1'b1;
            if (tone_count == tone_last) begin
                tone_count <= '0;
                tone       <= ~tone;
            end else begin
                tone_count <= tone_count + 1'b1;
            end
        end
    end

    assign piezo   = playing && tone;
    assign piezo_n = playing && !tone;

endmodule
