module piezo_drv #(
    parameter bit fast_sim = 1'b1
)(
    input  logic clk,
    input  logic rst_n,
    input  logic en_steer,
    input  logic too_fast,
    input  logic batt_low,
    output logic piezo,
    output logic piezo_n
);

    typedef enum logic [1:0] {S_IDLE, S_PLAY, S_GAP} state_t;
    typedef enum logic [1:0] {M_SILENT, M_NORMAL, M_BATTERY, M_FAST} mode_t;

    state_t state;
    mode_t mode, requested_mode;
    logic [2:0] note_index;
    localparam integer DURATION_W = fast_sim ? 18 : 24;
    localparam integer PERIOD_W   = fast_sim ? 8 : 14;
    localparam integer REPEAT_W   = fast_sim ? 22 : 28;

    logic [DURATION_W-1:0] duration_cnt;
    logic [PERIOD_W-1:0] period_cnt;
    logic [REPEAT_W-1:0] repeat_cnt;
    logic wave;

    localparam int unsigned SPEEDUP = fast_sim ? 64 : 1;
    localparam int unsigned REPEAT_CYCLES = 150_000_000 / SPEEDUP;

    logic [2:0] note_id;
    logic [24:0] duration_limit;
    logic [PERIOD_W-1:0] half_period;
    logic start_tune, abort_tune, advance_note, last_note;

    always_comb begin
        if (too_fast)       requested_mode = M_FAST;
        else if (batt_low)  requested_mode = M_BATTERY;
        else if (en_steer)  requested_mode = M_NORMAL;
        else                requested_mode = M_SILENT;
    end

    // Each index refers to a position in the six-note Charge fanfare.
    always_comb begin
        if (mode == M_BATTERY) note_id = 3'd5 - note_index;
        else                   note_id = note_index;
    end

    // Full fanfare: G6 C7 E7 G7 E7 G7.
    // Reverse mode plays all six notes in reverse order.
    always_comb begin
        case (note_id)
            3'd0: duration_limit = 25'd8388608;  // 2^23
            3'd1: duration_limit = 25'd8388608;
            3'd2: duration_limit = 25'd8388608;
            3'd3: duration_limit = 25'd12582912; // 2^23 + 2^22
            3'd4: duration_limit = 25'd4194304;  // 2^22
            3'd5: duration_limit = 25'd16777216; // 2^24
            default: duration_limit = 25'd8388608;
        endcase
        duration_limit = duration_limit / SPEEDUP;
    end

    // Constant divisions: no signal-dependent divider in the tone lookup.
    localparam integer HP_G6 = (50_000_000 + 1568 * SPEEDUP) / (2 * 1568 * SPEEDUP);
    localparam integer HP_C7 = (50_000_000 + 2093 * SPEEDUP) / (2 * 2093 * SPEEDUP);
    localparam integer HP_E7 = (50_000_000 + 2637 * SPEEDUP) / (2 * 2637 * SPEEDUP);
    localparam integer HP_G7 = (50_000_000 + 3136 * SPEEDUP) / (2 * 3136 * SPEEDUP);

    always_comb begin
        case (note_id)
            3'd0:       half_period = HP_G6;
            3'd1:       half_period = HP_C7;
            3'd2, 3'd4: half_period = HP_E7;
            3'd3, 3'd5: half_period = HP_G7;
            default:    half_period = HP_G6;
        endcase
    end

    assign last_note = (mode == M_FAST) ? (note_index == 3'd2) :
                                               (note_index == 3'd5);

    assign start_tune =
          ((state == S_IDLE) && (requested_mode != M_SILENT))
        || ((state == S_GAP) &&
            ((requested_mode == M_FAST) ||
             ((repeat_cnt == REPEAT_CYCLES - 1) && (requested_mode != M_SILENT))))
        || ((state == S_PLAY) && too_fast && (mode != M_FAST));

    assign abort_tune = (state == S_PLAY) && (mode == M_FAST) && !too_fast;
    assign advance_note = (state == S_PLAY) &&
                           (duration_cnt == duration_limit - 1) &&
                           !start_tune && !abort_tune;

    // Controller and note index.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            mode       <= M_SILENT;
            note_index <= 3'd0;
        end else if (start_tune) begin
            state      <= S_PLAY;
            mode       <= requested_mode;
            note_index <= 3'd0;
        end else if (abort_tune) begin
            state      <= S_IDLE;
            mode       <= M_SILENT;
            note_index <= 3'd0;
        end else if ((state == S_GAP) && (requested_mode == M_SILENT)) begin
            state      <= S_IDLE;
            mode       <= M_SILENT;
        end else if (advance_note) begin
            if (last_note) begin
                note_index <= 3'd0;
                if (mode != M_FAST)
                    state <= S_GAP;
            end else begin
                note_index <= note_index + 3'd1;
            end
        end
    end

    // Counter 1: elapsed clock cycles for the current note.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) duration_cnt <= '0;
        else if (start_tune || abort_tune || advance_note || state != S_PLAY)
            duration_cnt <= '0;
        else duration_cnt <= duration_cnt + 1'b1;
    end

    // Counter 2: square-wave half period and tone output.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            period_cnt <= '0;
            wave <= 1'b0;
        end else if (start_tune || abort_tune || advance_note || state != S_PLAY) begin
            period_cnt <= '0;
            wave <= 1'b0;
        end else if (period_cnt == half_period - 1) begin
            period_cnt <= '0;
            wave <= ~wave;
        end else begin
            period_cnt <= period_cnt + 1'b1;
        end
    end

    // Counter 3: interval measured from the start of a tune.
    // Saturation is intentional: the GAP state can observe expiration.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) repeat_cnt <= '0;
        else if (start_tune || state == S_IDLE) repeat_cnt <= '0;
        else if (repeat_cnt < REPEAT_CYCLES - 1)
            repeat_cnt <= repeat_cnt + 1'b1;
    end

    // Silence both pins while idle or waiting for the next repetition.
    assign piezo   = (state == S_PLAY) ? wave  : 1'b0;
    assign piezo_n = (state == S_PLAY) ? ~wave : 1'b0;
endmodule
