`timescale 1ns/1ps

// Capacity 2**ADDR words. Both clocks must run through reset release.
module async_fifo #(parameter WIDTH=8, ADDR=4)(
    input wclk,rclk,arst_n,
    input push,pop,
    input [WIDTH-1:0] wdata,
    output reg [WIDTH-1:0] rdata,
    output reg full,empty,
    output wready,rvalid
);
    (* ASYNC_REG = "TRUE" *) reg [1:0] wreset,rreset;
    always @(posedge wclk or negedge arst_n)
        if (!arst_n) wreset <= 2'b11;
        else wreset <= {wreset[0],1'b0};
    always @(posedge rclk or negedge arst_n)
        if (!arst_n) rreset <= 2'b11;
        else rreset <= {rreset[0],1'b0};

    // Only the reset synchronizers see raw deassertion. Each domain
    // releases its pointers, flags and crossing stages on its own clock.
    wire wrst_n = ~wreset[1];
    wire rrst_n = ~rreset[1];

    reg [WIDTH-1:0] mem [0:(1<<ADDR)-1];
    reg [ADDR:0] wb,rb,wgray,rgray;
    (* ASYNC_REG = "TRUE" *) reg [ADDR:0] wmeta,wsync,rmeta,rsync;
    always @(posedge wclk or negedge wrst_n)
        if (!wrst_n) begin rmeta <= 0; rsync <= 0; end
        else begin rmeta <= rgray; rsync <= rmeta; end
    always @(posedge rclk or negedge rrst_n)
        if (!rrst_n) begin wmeta <= 0; wsync <= 0; end
        else begin wmeta <= wgray; wsync <= wmeta; end

    assign wready = wrst_n && !full;
    assign rvalid = rrst_n && !empty;
    wire take_w = push && wready;
    wire take_r = pop && rvalid;
    wire [ADDR:0] wn = wb + {{ADDR{1'b0}},take_w};
    wire [ADDR:0] rn = rb + {{ADDR{1'b0}},take_r};
    wire [ADDR:0] wg = wn ^ (wn >> 1);
    wire [ADDR:0] rg = rn ^ (rn >> 1);
    // One complete lap flips the top two reflected-Gray bits.
    wire [ADDR:0] opposite = rsync ^ {2'b11,{(ADDR-1){1'b0}}};

    always @(posedge wclk) if (take_w) mem[wb[ADDR-1:0]] <= wdata;
    always @(posedge rclk) if (take_r) rdata <= mem[rb[ADDR-1:0]];
    always @(posedge wclk or negedge wrst_n)
        if (!wrst_n) begin wb <= 0; wgray <= 0; full <= 0; end
        else begin wb <= wn; wgray <= wg; full <= (wg == opposite); end
    always @(posedge rclk or negedge rrst_n)
        if (!rrst_n) begin rb <= 0; rgray <= 0; empty <= 1; end
        else begin rb <= rn; rgray <= rg; empty <= (rg == wsync); end
endmodule
