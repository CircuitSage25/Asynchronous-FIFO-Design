`timescale 1ns/1ps
module check_v;

    reg wclk,rclk,arst_n,push,pop;
    reg [7:0] data;
    wire [7:0] q;
    wire full,empty,ready,valid;
    async_fifo dut(wclk,rclk,arst_n,push,pop,data,q,full,empty,ready,valid);
    integer n,reads,writes,simultaneous;
    reg wr,rd;
    task both;
        begin
            #4 wclk=1; rclk=1;
            #4 wclk=0; rclk=0;
        end
    endtask
    initial begin
        wclk=0; rclk=0; push=0; pop=0; arst_n=1; data=8'hfe;
        #1 arst_n=0; both; arst_n=1; repeat(3) both;
        push=1;
        repeat(16) both;
        if (full!==1 || valid!==1) begin $display("FAIL initial fill"); $stop; end
        // Reset a full queue between edges. Leave the read clock stopped.
        #1 arst_n=0; #1;
        if ({ready,valid,empty,full}!==4'b0010) begin $display("FAIL async flush"); $stop; end
        push=0; arst_n=1;
        repeat (2) begin #4 wclk=1; #4 wclk=0; end
        if (ready!==1 || valid!==0) begin $display("FAIL independent release"); $stop; end
        repeat(2) both;
        writes=0; reads=0; simultaneous=0;
        // Present data before each coincident pair and sample registered Q after it.
        for(n=0;n<200;n=n+1) begin
            push=(writes<128); pop=1; data=writes[7:0];
            wr=push && ready; rd=pop && valid;
            if (wr && rd) simultaneous=simultaneous+1;
            both;
            if (rd) begin
                if (reads>=writes || q!==reads[7:0]) begin
                    $display("FAIL read %d got %h writes %d",reads,q,writes); $stop;
                end
                reads=reads+1;
            end
            if (wr) writes=writes+1;
        end
        if (reads!=128 || writes!=128 || empty!==1 || full!==0 || simultaneous<100) begin
            $display("FAIL drain reads=%d writes=%d overlap=%d",reads,writes,simultaneous); $stop;
        end
        $display("PASS reset at full | stopped read clock | 128 ordered bytes | %0d simultaneous transfers",simultaneous);
        $finish;
    end
endmodule
