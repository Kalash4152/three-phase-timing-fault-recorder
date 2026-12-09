`default_nettype none
`timescale 1ns/1ps
module tpfr_core (
    input  wire       clk,
    input  wire       arst_n,
    input  wire [2:0] phase_pins,
    input  wire       arm_pin,
    input  wire       profile_pin,
    input  wire       read_next_pin,
    output wire       record_valid,
    output wire [7:0] record_byte
);
    (* ASYNC_REG = "TRUE" *) reg [1:0] reset_sync;
    always @(posedge clk or negedge arst_n) begin
        if (!arst_n)
            reset_sync <= 2'b00;
        else
            reset_sync <= {reset_sync[0], 1'b1};
    end
    wire reset_released = reset_sync[1];

    // Bit order is phases C:B:A, ARM, PROFILE, READ_NEXT.
    (* ASYNC_REG = "TRUE" *) reg [5:0] input_meta;
    (* ASYNC_REG = "TRUE" *) reg [5:0] input_sync;
    reg [2:0] previous_phase;
    reg previous_arm, previous_read;
    reg [1:0] guard_count;
    reg [21:0] clock_tick;

    wire guard_finished = guard_count == 2'd3;
    wire accepted_arm = guard_finished && input_sync[2] && !previous_arm;
    wire accepted_read = guard_finished && input_sync[0] && !previous_read;
    wire [2:0] rise_mask = input_sync[5:3] & ~previous_phase;

    reg [2:0] newest, middle, oldest;
    wire can_merge_middle = (|(oldest)) && ((oldest & middle) == 3'b000);
    wire [2:0] oldest_and_middle = oldest | (can_merge_middle ? middle : 3'b000);
    wire can_merge_newest = can_merge_middle && ((oldest_and_middle & newest) == 3'b000);
    wire [2:0] event_mask = oldest_and_middle | (can_merge_newest ? newest : 3'b000);

    always @(posedge clk) begin
        if (!reset_released) begin
            input_meta <= 6'b0;
            input_sync <= 6'b0;
            previous_phase <= 3'b0;
            previous_arm <= 1'b0;
            previous_read <= 1'b0;
            guard_count <= 2'd0;
            clock_tick <= 22'd0;
        end else begin
            input_meta <= {phase_pins, arm_pin, profile_pin, read_next_pin};
            input_sync <= input_meta;
            previous_phase <= input_sync[5:3];
            previous_arm <= input_sync[2];
            previous_read <= input_sync[0];
            if (!guard_finished)
                guard_count <= guard_count + 1'b1;
            clock_tick <= clock_tick + 1'b1;
        end
    end

    // At tick T the three stages contain raw observations at T-3 through T-1.
    // An overlapping label ends the current group without swallowing that tick.
    always @(posedge clk) begin
        if (!reset_released || !guard_finished || accepted_arm) begin
            oldest <= 3'b000;
            middle <= 3'b000;
            newest <= 3'b000;
        end else begin
            oldest <= can_merge_middle ? 3'b000 : middle;
            middle <= can_merge_newest ? 3'b000 : newest;
            newest <= rise_mask;
        end
    end

    wire captured_valid;
    wire [7:0] captured_byte;
    tpfr_capture capture (
        .clk(clk), .rst_n(reset_released), .arm(accepted_arm), .profile(input_sync[1]),
        .read_next(accepted_read), .clock_tick(clock_tick), .event_mask(event_mask),
        .record_valid(captured_valid), .record_byte(captured_byte)
    );
    assign record_valid = arst_n && captured_valid;
    assign record_byte = arst_n ? captured_byte : 8'h00;
endmodule
`default_nettype wire

