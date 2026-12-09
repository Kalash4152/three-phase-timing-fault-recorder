`default_nettype none
`timescale 1ns/1ps
module tt_um_kalash4152_tpfr (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire valid;
    tpfr_core recorder (
        .clk(clk), .arst_n(rst_n), .phase_pins(ui_in[2:0]),
        .arm_pin(ui_in[3]), .profile_pin(ui_in[4]), .read_next_pin(ui_in[5]),
        .record_valid(valid), .record_byte(uo_out)
    );
    assign uio_oe = 8'h01;
    assign uio_out = {7'b0, valid};
    wire _unused = &{ena, uio_in, ui_in[7:6], 1'b0};
endmodule
`default_nettype wire

