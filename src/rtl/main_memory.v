`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: 
// Module: main_memory
// Revision: 0.02 - File Created
// ROLE:   Simulated / Synthesizable Backing Store (Main Memory) for Cache Testing.
//         - Latches mem_addr on the 1-cycle mem_req pulse from cache_controller.
//         - Waits READ_LATENCY clock cycles to model slow off-chip / DRAM latency.
//         - Outputs 32-bit word data on mem_rdata and pulses mem_ready for 1 cycle.
//////////////////////////////////////////////////////////////////////////////////

module main_memory #(
    parameter integer ADDR_WIDTH   = 32,   // 32-bit byte-addressable address bus
    parameter integer DATA_WIDTH   = 32,   // 32-bit word width
    parameter integer MEM_DEPTH    = 1024, // Number of 32-bit words (1024 words = 4 KB)
    parameter integer READ_LATENCY = 4     // Clock cycles of delay before asserting mem_ready (min 1)
)(
    input  wire                  clk,
    input  wire                  reset,

    // --- Interface to cache_top / cache_controller ---
    input  wire                  mem_req,   // 1-cycle read request strobe from cache_controller
    input  wire [ADDR_WIDTH-1:0] mem_addr,  // Word-aligned byte address (bottom 2 bits = 2'b00)
    output reg  [DATA_WIDTH-1:0] mem_rdata, // 32-bit data word returned to cache
    output reg                   mem_ready  // 1-cycle strobe indicating mem_rdata is valid
);

    // Number of bits needed to index MEM_DEPTH words (log2(1024) = 10 bits)
    localparam integer MEM_ADDR_BITS = $clog2(MEM_DEPTH);

    // -------------------------------------------------------------------------
    // Physical Memory Array (1024 x 32-bit words = 4 KB)
    // -------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] mem_array [0:MEM_DEPTH-1];

    // Pre-load memory with known, recognizable values for simulation & FPGA testing.
    // Example:
    //   Byte address 0x0000_0000 (word 0) -> 32'hA5A5_0000
    //   Byte address 0x0000_0004 (word 1) -> 32'hA5A5_0001
    //   Byte address 0x0000_0400 (word 256 -> collides with line 0!) -> 32'hA5A5_0100
    integer init_idx;
    initial begin
        for (init_idx = 0; init_idx < MEM_DEPTH; init_idx = init_idx + 1) begin
            mem_array[init_idx] = 32'hA5A5_0000 + init_idx[31:0];
        end
    end

    // -------------------------------------------------------------------------
    // Internal Latency Counter & Address Latch Registers
    // -------------------------------------------------------------------------
    reg                      busy;         // 1 while a memory read is in progress
    reg [ADDR_WIDTH-1:0]     latched_addr; // Holds the requested byte address during wait cycles
    reg [7:0]                wait_counter; // Counts down READ_LATENCY cycles
    // Keeps mem_ready asserted for one extra clock cycle.
    // This gives the cache controller a complete clock edge at which
    // it can safely capture the memory response.
    reg [1:0] ready_hold_count;
    
    // Convert 32-bit byte address into a word index by dropping the 2 byte-offset bits [1:0].
    // Only take the lower MEM_ADDR_BITS so addresses wrap cleanly within MEM_DEPTH.
    wire [MEM_ADDR_BITS-1:0] word_index = latched_addr[MEM_ADDR_BITS + 1 : 2];

    // -------------------------------------------------------------------------
    // Sequential Read State & Latency Logic
    // -------------------------------------------------------------------------
        always @(posedge clk) begin
            if (reset) begin
            busy             <= 1'b0;
            latched_addr     <= {ADDR_WIDTH{1'b0}};
            wait_counter     <= 8'd0;
            ready_hold_count <= 2'd0;
            mem_rdata        <= {DATA_WIDTH{1'b0}};
            mem_ready        <= 1'b0;
        end
        else begin

            // Hold mem_ready high for the additional response cycle.
            // While this is active, do not accept another memory request.
            if (ready_hold_count != 2'd0) begin
                mem_ready        <= 1'b1;
                ready_hold_count <= ready_hold_count - 2'd1;
            end
            else begin
                // Default value: mem_ready is normally low.
                mem_ready <= 1'b0;

                if (!busy) begin
                    // Idle: wait for a one-cycle request from the controller.
                    if (mem_req) begin
                        // Capture the requested byte address.
                        latched_addr <= mem_addr;

                        if (READ_LATENCY <= 1) begin
                            // Immediate response for minimum-latency mode.
                            mem_rdata <=
                                mem_array[mem_addr[MEM_ADDR_BITS + 1 : 2]];

                            // Assert ready now and hold it for one more cycle.
                            mem_ready        <= 1'b1;
                            ready_hold_count <= 2'd1;
                        end
                        else begin
                            // Begin the multi-cycle memory delay.
                            busy         <= 1'b1;
                            wait_counter <= READ_LATENCY[7:0] - 8'd1;
                        end
                    end
                end
                else begin
                    // A memory read is currently in progress.
                    if (wait_counter == 8'd1) begin
                        // Return the requested word.
                        mem_rdata <= mem_array[word_index];

                        // Assert ready for the response cycle.
                        mem_ready <= 1'b1;

                        // Keep ready high for one additional clock cycle so
                        // the cache controller can sample it safely.
                        ready_hold_count <= 2'd1;

                        // The memory is available for a future request after
                        // the response-hold period finishes.
                        busy <= 1'b0;
                    end
                    else begin
                        // Continue counting down the memory latency.
                        wait_counter <= wait_counter - 8'd1;
                    end
                end
            end
        end
    end

endmodule
