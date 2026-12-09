`default_nettype none
`timescale 1ns/1ps
module tpfr_capture (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        arm,
    input  wire        profile,
    input  wire        read_next,
    input  wire [21:0] clock_tick,
    input  wire [2:0]  event_mask,
    output wire        record_valid,
    output wire [7:0]  record_byte
);
    localparam [2:0] IDLE = 3'd0, LEARN = 3'd1, MONITOR = 3'd2,
                     POST = 3'd3, FROZEN = 3'd4;
    localparam [2:0] STARTUP_TIMEOUT = 3'd1, LATE_OR_MISSING = 3'd2,
                     COINCIDENT = 3'd3, REPEAT_LABEL = 3'd4,
                     SEQUENCE = 3'd5, EARLY = 3'd6;
    localparam [21:0] STARTUP_TICKS = 22'd2500000;

    reg [2:0] state;
    reg selected_profile;
    reg learned;
    reg [19:0] period;
    reg [1:0] gaps_seen;
    reg [19:0] smallest_scaled_gap, largest_scaled_gap;
    reg [21:0] origin;
    reg [21:0] completion_elapsed;
    reg completed_full;
    reg [2:0] cause, trigger_mask;
    reg unresolved;

    // Preserve the running history in place when a fault is accepted.
    reg [24:0] pre_oldest, pre_middle, pre_newest;
    reg [24:0] post_first, post_second, post_third;
    reg [1:0] pre_count, post_count;
    reg [4:0] address;

    wire [21:0] event_tick = clock_tick - 22'd3;
    wire [24:0] event_word = {event_mask, event_tick};
    wire [21:0] since_origin = event_tick - origin;
    wire [21:0] gap = event_tick - pre_newest[21:0];
    wire [21:0] candidate_period = event_tick - pre_oldest[21:0];
    wire [23:0] wide_gap = {2'b00, gap};
    wire [23:0] scaled_gap_full = wide_gap + (wide_gap << 1);
    // Neither legal comparison window reaches this clamp. All large gaps
    // still compare above the upper edge, without retaining extra state bits.
    wire [19:0] scaled_gap = |scaled_gap_full[23:20] ? 20'hfffff : scaled_gap_full[19:0];

    wire [19:0] p = period;
    wire [19:0] q = candidate_period[19:0];
    wire [19:0] p_window = p >> 5;
    wire [19:0] q_window = q >> 5;
    wire [19:0] p_margin = p_window + (p_window << 1);
    wire [19:0] q_margin = q_window + (q_window << 1);
    wire [19:0] q_lower = q - q_margin;
    wire [20:0] q_upper = {1'b0, q} + {1'b0, q_margin};
    wire [19:0] min_scaled = (scaled_gap < smallest_scaled_gap) ? scaled_gap : smallest_scaled_gap;
    wire [19:0] max_scaled = (scaled_gap > largest_scaled_gap) ? scaled_gap : largest_scaled_gap;
    wire [19:0] profile_min = selected_profile ? 20'd437500 : 20'd21875;
    wire [19:0] profile_max = selected_profile ? 20'd562500 : 20'd28125;
    wire good_candidate = !(|candidate_period[21:20]) && q >= profile_min &&
        q <= profile_max && min_scaled >= q_lower && {1'b0, max_scaled} <= q_upper;
    wire periods_agree = q >= p - p_window && {1'b0, q} <= {1'b0, p} + {1'b0, p_window};

    wire [19:0] nominal = selected_profile ? 20'd500000 : 20'd25000;
    wire [21:0] post_limit = {2'b00, (learned ? p : nominal)};
    wire startup_due = state == LEARN && since_origin == STARTUP_TICKS;
    wire live_due = state == MONITOR &&
        {1'b0, scaled_gap} > {1'b0, p} + {1'b0, p_margin};
    wire post_due = state == POST && since_origin == post_limit;
    wire saw_event = |event_mask;
    wire multiple_labels = (event_mask[0] && (event_mask[1] || event_mask[2])) ||
                           (event_mask[1] && event_mask[2]);
    wire has_history = pre_count != 0;
    wire [2:0] previous_mask = pre_newest[24:22];
    wire [2:0] expected_mask = has_history ?
                              {previous_mask[1:0], previous_mask[2]} : 3'b000;
    reg [2:0] event_cause;
    wire entering_fault = startup_due || live_due ||
                          (saw_event && event_cause != 3'd0);
    always @* begin
        event_cause = 3'd0;
        if (multiple_labels)
            event_cause = COINCIDENT;
        else if (has_history && event_mask == previous_mask)
            event_cause = REPEAT_LABEL;
        else if (has_history && event_mask != expected_mask)
            event_cause = SEQUENCE;
        else if (state == MONITOR && scaled_gap < p - p_margin)
            event_cause = EARLY;
    end

    always @(posedge clk) begin
        if (!rst_n || arm) begin
            state <= rst_n ? LEARN : IDLE;
            selected_profile <= rst_n && profile;
            learned <= 1'b0;
            period <= 20'd0;
            gaps_seen <= 2'd0;
            origin <= clock_tick;
            pre_count <= 2'd0;
            post_count <= 2'd0;
            unresolved <= 1'b0;
            address <= 5'd0;
        end else begin
            case (state)
                LEARN, MONITOR: begin
                    if (entering_fault) begin
                        if (startup_due)
                            cause <= STARTUP_TIMEOUT;
                        else if (live_due)
                            cause <= LATE_OR_MISSING;
                        else
                            cause <= event_cause;
                        trigger_mask <= (startup_due || live_due) ? 3'b000 : event_mask;
                        origin <= event_tick;
                        state <= POST;
                        if (saw_event) begin
                            post_first <= event_word;
                            post_count <= 2'd1;
                            unresolved <= multiple_labels;
                        end
                    end else if (saw_event) begin
                        pre_oldest <= pre_middle;
                        pre_middle <= pre_newest;
                        pre_newest <= event_word;
                        if (pre_count != 2'd3)
                            pre_count <= pre_count + 1'b1;

                        if (has_history) begin
                            if (gaps_seen == 2'd2) begin
                                gaps_seen <= 2'd0;
                                if (state == LEARN) begin
                                    period <= good_candidate ? q : 20'd0;
                                    if (good_candidate && p != 20'd0 && periods_agree) begin
                                        learned <= 1'b1;
                                        state <= MONITOR;
                                    end
                                end else if (good_candidate && periods_agree) begin
                                    period <= q;
                                end
                            end else begin
                                gaps_seen <= gaps_seen + 1'b1;
                                smallest_scaled_gap <= gaps_seen == 2'd0 ? scaled_gap : min_scaled;
                                largest_scaled_gap <= gaps_seen == 2'd0 ? scaled_gap : max_scaled;
                            end
                        end
                    end
                end
                POST: begin
                    if (saw_event) begin
                        case (post_count)
                            2'd0: post_first <= event_word;
                            2'd1: post_second <= event_word;
                            2'd2: post_third <= event_word;
                            default: begin end
                        endcase
                        post_count <= post_count + 1'b1;
                        unresolved <= unresolved || multiple_labels;
                    end
                    if ((post_count == 2'd2 && saw_event) || post_due) begin
                        completed_full <= post_count == 2'd2 && saw_event;
                        completion_elapsed <= since_origin;
                        state <= FROZEN;
                    end
                end
                FROZEN: begin
                    if (read_next && address != 5'd31)
                        address <= address + 1'b1;
                end
                default: begin end
            endcase
        end
    end

    // Empty slots are zeroed at readout. Slot flops do not require clearing.
    wire [24:0] pre0 = (pre_count == 2'd3) ? pre_oldest :
                       (pre_count == 2'd2) ? pre_middle :
                       (pre_count == 2'd1) ? pre_newest : 25'd0;
    wire [24:0] pre1 = (pre_count == 2'd3) ? pre_middle :
                       (pre_count == 2'd2) ? pre_newest : 25'd0;
    wire [24:0] pre2 = (pre_count == 2'd3) ? pre_newest : 25'd0;
    wire [24:0] post0 = (post_count != 2'd0) ? post_first : 25'd0;
    wire [24:0] post1 = (post_count >= 2'd2) ? post_second : 25'd0;
    wire [24:0] post2 = (post_count == 2'd3) ? post_third : 25'd0;
    wire [255:0] payload = {
        2'b00, post2, post1, post0, pre2, pre1, pre0,
        2'b00, completion_elapsed, 2'b00, origin, 4'b0000, (learned ? period : 20'd0),
        2'b00, trigger_mask, expected_mask,
        selected_profile, 1'b0, unresolved, learned, post_count, pre_count,
        1'b0, !learned, !completed_full, completed_full, 1'b0, cause,
        8'h01
    };
    assign record_valid = rst_n && (state == FROZEN);
    assign record_byte = record_valid ? payload[{address, 3'b000} +: 8] : 8'h00;
endmodule
`default_nettype wire

