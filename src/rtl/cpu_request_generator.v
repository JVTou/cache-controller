`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: 
// Module: cpu_request_generator
// Revision: 0.02 - File Created
// ROLE:   
//////////////////////////////////////////////////////////////////////////////////

module cpu_request_generator #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    input  wire                  clk,
    input  wire                  reset,

    // Interface to cache_top
    output reg                   cpu_req,
    output reg [ADDR_WIDTH-1:0] cpu_addr,
    input  wire [DATA_WIDTH-1:0] cpu_rdata,
    input  wire                  cpu_ready,

    // Cache status signals
    input  wire                  cache_hit,
    input  wire                  cache_miss,

    // Generator status
    output reg                  done,
    output reg                  error
);

    localparam [2:0] S_START = 3'd0;
    localparam [2:0] S_ISSUE = 3'd1;
    localparam [2:0] S_WAIT  = 3'd2;
    localparam [2:0] S_DROP  = 3'd3;
    localparam [2:0] S_DONE  = 3'd4;

    reg [2:0] state;
    reg [3:0] request_number;

    reg saw_hit;
    reg saw_miss;

    reg [ADDR_WIDTH-1:0] expected_addr;
    reg [DATA_WIDTH-1:0] expected_data;
    reg                  expected_hit;

    /*
- Requests copied from tb_cache_system:
     *
- 0: 0000_0000 -> A5A5_0000 MISS
- 1: 0000_0004 -> A5A5_0001 HIT
- 2: 0000_0008 -> A5A5_0002 HIT
- 3: 0000_000C -> A5A5_0003 HIT
- 4: 0000_0000 -> A5A5_0000 HIT
- 5: 0000_0006 -> A5A5_0001 HIT
- 6: 0000_0400 -> A5A5_0100 MISS
- 7: 0000_0400 -> A5A5_0100 HIT
- 8: 0000_0000 -> A5A5_0000 MISS
     */
    always @(*) begin
        expected_addr = 32'h0000_0000;
        expected_data = 32'hA5A5_0000;
        expected_hit  = 1'b0;

        case (request_number)
            4'd0: begin
                expected_addr = 32'h0000_0000;
                expected_data = 32'hA5A5_0000;
                expected_hit  = 1'b0;
            end

            4'd1: begin
                expected_addr = 32'h0000_0004;
                expected_data = 32'hA5A5_0001;
                expected_hit  = 1'b1;
            end

            4'd2: begin
                expected_addr = 32'h0000_0008;
                expected_data = 32'hA5A5_0002;
                expected_hit  = 1'b1;
            end

            4'd3: begin
                expected_addr = 32'h0000_000C;
                expected_data = 32'hA5A5_0003;
                expected_hit  = 1'b1;
            end

            4'd4: begin
                expected_addr = 32'h0000_0000;
                expected_data = 32'hA5A5_0000;
                expected_hit  = 1'b1;
            end

            4'd5: begin
                expected_addr = 32'h0000_0006;
                expected_data = 32'hA5A5_0001;
                expected_hit  = 1'b1;
            end

            4'd6: begin
                expected_addr = 32'h0000_0400;
                expected_data = 32'hA5A5_0100;
                expected_hit  = 1'b0;
            end

            4'd7: begin
                expected_addr = 32'h0000_0400;
                expected_data = 32'hA5A5_0100;
                expected_hit  = 1'b1;
            end

            4'd8: begin
                expected_addr = 32'h0000_0000;
                expected_data = 32'hA5A5_0000;
                expected_hit  = 1'b0;
            end
        endcase
    end

    always @(posedge clk) begin
        if (reset) begin
            state          <= S_START;
            request_number <= 4'd0;
            cpu_req        <= 1'b0;
            cpu_addr       <= {ADDR_WIDTH{1'b0}};
            done           <= 1'b0;
            error          <= 1'b0;
            saw_hit        <= 1'b0;
            saw_miss       <= 1'b0;
        end
        else begin
            case (state)

                S_START: begin
                    cpu_req <= 1'b0;
                    done    <= 1'b0;
                    state   <= S_ISSUE;
                end

                S_ISSUE: begin
                    cpu_addr <= expected_addr;
                    cpu_req  <= 1'b1;
                    saw_hit  <= 1'b0;
                    saw_miss <= 1'b0;
                    state    <= S_WAIT;
                end

                S_WAIT: begin
                    // Record hit/miss pulses while request is active
                    if (cache_hit)
                        saw_hit <= 1'b1;

                    if (cache_miss)
                        saw_miss <= 1'b1;

                    if (cpu_ready) begin
                        // Check returned data
                        if (cpu_rdata !== expected_data)
                            error <= 1'b1;

                        // Include the current hit/miss signal in the check
                        if (expected_hit && !(saw_hit || cache_hit))
                            error <= 1'b1;

                        if (!expected_hit && !(saw_miss || cache_miss))
                            error <= 1'b1;

                        // Drop request after completion
                        cpu_req <= 1'b0;
                        state   <= S_DROP;
                    end
                end

                S_DROP: begin
                    // Gives cache_top one full cycle with cpu_req low
                    if (request_number == 4'd8) begin
                        done  <= 1'b1;
                        state <= S_DONE;
                    end
                    else begin
                        request_number <= request_number + 1'b1;
                        state          <= S_ISSUE;
                    end
                end

                S_DONE: begin
                    cpu_req <= 1'b0;
                    done    <= 1'b1;
                end

                default: begin
                    state <= S_START;
                end

            endcase
        end
    end

endmodule