`timescale 1ns/1ps
module bench;

    reg wclk=0,rclk=0,arst_n=1,push=0,pop=0;
    reg [7:0] wdata=0;
    wire [7:0] rdata;
    wire full,empty,wready,rvalid;
    async_fifo dut(.*);
    reg [7:0] model[0:15];
    reg [7:0] expected;
    reg [31:0] seed=32'hbabe0123;
    integer count=0,head=0,tail=0,writes=0,reads=0,blocked_w=0,blocked_r=0;
    integer scenario,t,wp,rp,old_w,old_r;
    reg rise_w,rise_r,accepted;
    reg [16:0] occupancy=0;
    initial begin
        `ifndef VERILATOR
        $dumpfile("build/trace.vcd");
        $dumpvars(1,bench);
`endif
        #1;
        for (scenario=0;scenario<3;scenario=scenario+1) begin
            wp=(scenario==0)?4:(scenario==1)?12:8;
            rp=(scenario==0)?12:(scenario==1)?4:10;
            old_w=writes; old_r=reads;
            arst_n=0;
            #1;
            assert(empty && !full && !wready && !rvalid) else $fatal(1,"reset failed");
            // Offset the clocks to keep the model's two update events disjoint.
            for(t=0;t<6000;t=t+1) begin
                if(t==30) arst_n=1;
                rise_w=(t%wp==0);
                rise_r=(t%rp==1);
                seed=seed*1664525+1013904223;
                if (t%wp==wp/2) begin
                    wclk=0;
                    push=(t<300 || (t>=600 && t<5400 && seed[31]));
                    wdata=seed[23:16];
                end
                if (t%rp==rp/2+1) begin
                    rclk=0;
                    pop=(t>=300 && (t<600 || t>=5400 || seed[30]));
                end
                if(t==290) assert(full && count==16) else $fatal(1,"fill");
                if(t==590) assert(empty && count==0) else $fatal(1,"drain");
                accepted=0;
                if (rise_w) begin
                    if (push && wready) begin
                        assert(count<16) else $fatal(1,"overflow");
                        model[tail]=wdata; tail=(tail+1)%16; count=count+1; writes=writes+1;
                    end else if(push && full) blocked_w=blocked_w+1;
                    wclk=1;
                end
                if (rise_r) begin
                    if (pop && rvalid) begin
                        assert(count>0) else $fatal(1,"underflow");
                        accepted=1; expected=model[head];
                        head=(head+1)%16; count=count-1; reads=reads+1;
                    end else if(pop && empty) blocked_r=blocked_r+1;
                    rclk=1;
                end
                occupancy[count]=1;
                #1;
                if (accepted) assert(rdata===expected)
                    else $fatal(1,"read=%d got=%h expected=%h",reads,rdata,expected);
            end
            assert(count==0 && empty && !full && writes-old_w>64 && reads-old_r>64)
                else $fatal(1,"clock pair %d failed to drain",scenario);
        end
        assert(&occupancy && writes==reads && blocked_w>0 && blocked_r>0)
            else $fatal(1,"coverage");
        $display("COVER 3 clock pairs | occupancy 0..16 | blocked pushes %0d | blocked pops %0d",blocked_w,blocked_r);
        $display("PASS %0d writes | %0d ordered reads | 3 complete drains",writes,reads);
        $finish;
    end

endmodule
