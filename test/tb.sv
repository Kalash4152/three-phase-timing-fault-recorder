`default_nettype none
`timescale 1ns/1ps
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg [7:0] ui_in = 8'b0;
    wire [7:0] uo_out, uio_out, uio_oe;
    wire record_valid = uio_out[0];
    integer reference_tick = -3;
`ifdef GL_TEST
    supply1 vpwr;
    supply0 vgnd;
`endif

    always #20 clk = ~clk;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) reference_tick = -3;
        else reference_tick = reference_tick + 1;
    end

    tt_um_kalash4152_tpfr dut (
`ifdef GL_TEST
        .VPWR(vpwr), .VGND(vgnd),
`endif
        .ui_in(ui_in), .uo_out(uo_out), .uio_in(8'h55),
        .uio_out(uio_out), .uio_oe(uio_oe), .ena(1'b1), .clk(clk), .rst_n(rst_n)
    );
endmodule
`default_nettype wire
