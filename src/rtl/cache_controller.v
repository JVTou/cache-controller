`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: 
// Module: cache_controller
// Revision: 0.02 - File Created
// ROLE:   Control Path / Finite State Machine (FSM).
//         Manages CPU request handshaking, slices addresses into Tag/Index,
//         checks hit/miss status from cache_storage, fetches missing words
//         from main memory, and tracks hit/miss performance counters.
//////////////////////////////////////////////////////////////////////////////////

module cache_controller #(
    parameter integer ADDR_WIDTH = 32, // 32-bit byte-addressable address space (4 GB)
    parameter integer DATA_WIDTH = 32, // 32-bit data bus width
    parameter integer INDEX_BITS = 6,  // 6 bits -> 64 cache lines
    parameter integer TAG_BITS   = 22  // Remaining upper bits -> 32 - 6 - 4 = 22 tag bits
)(
    input  wire                  clk,
    input  wire                  reset,

    // --- CPU Interface (Master side) ---
    input  wire                  cpu_req,    // CPU asserts high to start a read transaction
    input  wire [ADDR_WIDTH-1:0] cpu_addr,   // Target 32-bit memory address from CPU
    output reg  [DATA_WIDTH-1:0] cpu_rdata,  // Data word returned to CPU
    output reg                   cpu_ready,  // 1-cycle pulse telling CPU that cpu_rdata is valid

    // --- Performance & Debug Outputs ---
    output reg                   cache_hit,  // 1-cycle pulse whenever a read hits in cache
    output reg                   cache_miss, // 1-cycle pulse whenever a read misses in cache
    output reg  [31:0]           hit_count,  // Running total of cache hits since reset
    output reg  [31:0]           miss_count, // Running total of cache misses since reset
    output wire [2:0]            debug_state,// Exposes current FSM state for waveform/ILA debugging

    // --- Main Memory Interface (Slave / Backing Store side) ---
    output reg                   mem_req,    // 1-cycle pulse requesting a read from main memory
    output wire [ADDR_WIDTH-1:0] mem_addr,   // Word-aligned 32-bit address sent to main memory
    input  wire [DATA_WIDTH-1:0] mem_rdata,  // Data word returned by main memory
    input  wire                  mem_ready,  // Main memory asserts high when mem_rdata is ready

    // --- Internal Interface to cache_storage ---
    output wire [INDEX_BITS-1:0] cache_index,// Line index sent to cache_storage
    output wire [TAG_BITS-1:0]   cache_tag,  // Tag bits sent to cache_storage for comparison
    output wire [1:0]            word_offset, //selects the word in the offset
    output wire [1:0]            refill_word_offset, //word currently being written during refill
    output wire                  cache_we,   // Write enable sent to cache_storage on a miss refill
    output wire                  cache_fill_done, //asserted only when refill word 3 arrives
    output wire [DATA_WIDTH-1:0] cache_wdata,// Data word routed from mem_rdata into cache_storage
    input  wire [DATA_WIDTH-1:0] cache_rdata,// Data word read out of cache_storage
    input  wire                  lookup_hit  // Hit/miss flag computed by cache_storage
);

    // Since each word is 32 bits (4 bytes), the bottom 2 bits of a byte address
    // select which byte inside the 4-byte word is referenced (log2(4) = 2).
    localparam integer WORDS_PER_LINE   = 4; //four 32-bit words per cache line
    localparam integer WORD_OFFSET_BITS = $clog2(WORDS_PER_LINE); //[3:2] used to select one of four words
    localparam integer BYTE_OFFSET_BITS = $clog2(DATA_WIDTH / 8); //[1:0] used to select one of four bytes in the word
    localparam integer LINE_OFFSET_BITS = WORD_OFFSET_BITS + BYTE_OFFSET_BITS; //2+2=4 offset total

    // -------------------------------------------------------------------------
    // FSM State Encoding (7 States)
    // -------------------------------------------------------------------------
    localparam [2:0] S_IDLE     = 3'd0; // Waiting for cpu_req to go high
    localparam [2:0] S_CHECK    = 3'd1; // Evaluating lookup_hit from cache_storage
    localparam [2:0] S_MEM_REQ  = 3'd2; // Asserting mem_req for 1 cycle on a cache miss
    localparam [2:0] S_MEM_WAIT = 3'd3; // Stalling until main memory asserts mem_ready
    localparam [2:0] S_REFILL_WRITE = 3'd4; // Writing the registered word into cache
    localparam [2:0] S_REFILL_WAIT  = 3'd5; // Waiting for cache read data to settle
    localparam [2:0] S_RESPOND  = 3'd6; // Pulsing cpu_ready for 1 cycle with valid cpu_rdata
    localparam [2:0] S_WAIT_LOW = 3'd7; // Waiting for CPU to drop cpu_req before next transaction

    reg [2:0]            state;
    reg [ADDR_WIDTH-1:0] request_addr;

    // Counts the word currently being refilled:
    // 0 = word 0, 1 = word 1, 2 = word 2, 3 = word 3.
    reg [1:0] refill_count;

    // Holds the current word address sent to main memory.
    reg [ADDR_WIDTH-1:0] refill_addr;

    // Holds the memory response while the cache waits to write it.
    reg [DATA_WIDTH-1:0] refill_data;
    
    // Expose the current FSM state for waveform/debugging.
    assign debug_state = state;

    // -------------------------------------------------------------------------
    // Address Breakdown
    // -------------------------------------------------------------------------
    // Current address format:
    //   [31:10] = 22-bit tag
    //   [9:4]   = 6-bit cache index
    //   [3:2]   = 2-bit word offset
    //   [1:0]   = 2-bit byte offset

    // Select one of the 64 cache lines.
    assign cache_index = request_addr[LINE_OFFSET_BITS + INDEX_BITS - 1 : LINE_OFFSET_BITS];
    // Select the memory block tag stored with the cache line.
    assign cache_tag = request_addr[ADDR_WIDTH - 1 : LINE_OFFSET_BITS + INDEX_BITS];
    // Select the requested 32-bit word within the cache line.
    assign word_offset = request_addr[WORD_OFFSET_BITS + BYTE_OFFSET_BITS - 1 : BYTE_OFFSET_BITS];
    // Select the word currently being written during refill.
    assign refill_word_offset = refill_count;

    // -------------------------------------------------------------------------
    // Cache Refill Control Signals
    // -------------------------------------------------------------------------

    // Write only during the dedicated refill-write state.
    // This keeps the write enable stable before the cache storage clock edge.
    assign cache_we = (state == S_REFILL_WRITE);
    // Mark the line valid only while writing refill word 3.
    assign cache_fill_done = cache_we && (refill_count == WORDS_PER_LINE - 1);
    // Use the registered memory response as the cache write data.
    assign cache_wdata = refill_data;
    // Send the current refill word address to main memory.
    assign mem_addr = refill_addr;

    // -------------------------------------------------------------------------
    // Moore Combinational Output Logic
    // -------------------------------------------------------------------------
    // Moore outputs depend ONLY on the current FSM state.
    // mem_req is pulsed high exclusively during S_MEM_REQ (1 clock cycle).
    always @(*) begin
        case (state)
            S_MEM_REQ: mem_req = 1'b1;
            default:   mem_req = 1'b0;
        endcase
    end

    // -------------------------------------------------------------------------
    // Sequential FSM Transitions & Control Registers
    // -------------------------------------------------------------------------
    
    always @(posedge clk) begin
        if (reset) begin
            state        <= S_IDLE;
            request_addr <= {ADDR_WIDTH{1'b0}};
            refill_count <= 2'd0;
            refill_addr  <= {ADDR_WIDTH{1'b0}};
            refill_data  <= {DATA_WIDTH{1'b0}};
            cpu_rdata    <= {DATA_WIDTH{1'b0}};
            cpu_ready    <= 1'b0;
            cache_hit    <= 1'b0;
            cache_miss   <= 1'b0;
            hit_count    <= 32'd0;
            miss_count   <= 32'd0;
        end
        else begin
            // Default pulse signals to 0 every clock cycle.
            // Any state that sets these to 1 will automatically create a clean 1-cycle pulse.
            cpu_ready  <= 1'b0;
            cache_hit  <= 1'b0;
            cache_miss <= 1'b0;

            case (state)
                // -------------------------------------------------------------
                // STATE 0: S_IDLE
                // Wait for CPU to initiate a read. Capture cpu_addr immediately
                // so the address doesn't get lost if the CPU changes its bus.
                // -------------------------------------------------------------
                S_IDLE: begin
                    if (cpu_req) begin
                        request_addr <= cpu_addr;
                        state        <= S_CHECK;
                    end
                end

                // -------------------------------------------------------------
                // STATE 1: S_CHECK
                // request_addr is now stable, so cache_storage has combinationally
                // computed lookup_hit and cache_rdata.
                // -------------------------------------------------------------
                S_CHECK: begin
                    if (lookup_hit) begin
                        // CACHE HIT PATH (Fast: 2 cycles total from S_IDLE to S_RESPOND)
                        cpu_rdata <= cache_rdata;        // Grab cached word
                        cache_hit <= 1'b1;               // Pulse hit indicator
                        hit_count <= hit_count + 32'd1;  // Increment hit counter
                        state     <= S_RESPOND;          // Skip memory fetch, respond immediately
                    end
                    else begin
                        // CACHE MISS PATH (Slow: must fetch from main memory)
                        cache_miss <= 1'b1;              // Pulse miss indicator
                        miss_count <= miss_count + 32'd1;// Increment miss counter
                        refill_count <= 2'd0;
                        // Clear the four line-offset bits so the address points
                        // to the beginning of the 16-byte cache line.
                        refill_addr <= {request_addr[ADDR_WIDTH-1:LINE_OFFSET_BITS],
                            {LINE_OFFSET_BITS{1'b0}}};
                        state      <= S_MEM_REQ;         // Go request word from main memory
                    end
                end

                // -------------------------------------------------------------
                // STATE 2: S_MEM_REQ
                // mem_req is high during this single cycle (via Moore always @(*) block).
                // Move immediately to S_MEM_WAIT on the next clock edge.
                // -------------------------------------------------------------
                S_MEM_REQ: begin
                    state <= S_MEM_WAIT;
                end

                // -------------------------------------------------------------
                // STATE 3: S_MEM_WAIT
                // Wait for slow main memory to finish reading and assert mem_ready.
                // On that clock edge:
                //   1. cache_we goes high -> cache_storage saves mem_rdata, tag, and valid=1.
                //   2. cpu_rdata latches mem_rdata -> forwards data directly to CPU.
                // -------------------------------------------------------------
                S_MEM_WAIT: begin
                    // Wait for main memory to indicate that mem_rdata is valid.
                    if (mem_ready) begin
                        // Capture the memory response into a register.
                        // The cache will write it during S_REFILL_WRITE.
                        refill_data <= mem_rdata;

                        // Move to a separate state so cache_we, cache_wdata,
                        // and the refill address are stable before the cache
                        // storage clock edge.
                        state <= S_REFILL_WRITE;
                    end
                end

                // -------------------------------------------------------------
                // STATE 4: S_REFILL_WRITE
                // // Writes the registered memory word into cache storage.
                // -------------------------------------------------------------

                S_REFILL_WRITE: begin
                    // During this entire state:
                    //   cache_we           = 1
                    //   cache_wdata        = refill_data
                    //   refill_word_offset = refill_count
                    //
                    // cache_storage writes the word on this clock edge.
                    if (refill_count == WORDS_PER_LINE - 1) begin
                    // Word 3 was written, so the complete cache line is valid.
                    // Wait one additional cycle before sampling cache_rdata.
                    // This allows the synthesized RAM output to settle.
                    state <= S_REFILL_WAIT;
                    end
                    else begin
                        // Advance to the next word in the same cache line.
                        refill_count <= refill_count + 2'd1;
                        refill_addr  <= refill_addr + 4;

                        // Request the next word from main memory.
                        state <= S_MEM_REQ;
                    end
                end
                // -------------------------------------------------------------
                // STATE 5: S_Wait
                // Present cpu_rdata to the CPU and pulse cpu_ready high for 1 cycle.
                // -------------------------------------------------------------
                 S_REFILL_WAIT: begin
                    // The cache line was written during the previous clock edge.
                    // Allow the asynchronous cache read output to settle before
                    // capturing the requested word for the CPU.
                    cpu_rdata <= cache_rdata;

                    // The data is now captured and can be presented to the CPU.
                    state <= S_RESPOND;
                end
                
                // -------------------------------------------------------------
                // STATE 6: S_RESPOND
                // Present cpu_rdata to the CPU and pulse cpu_ready high for 1 cycle.
                // -------------------------------------------------------------
                S_RESPOND: begin
                    // cpu_rdata was already captured:
                    //   - during S_CHECK for a hit
                    //   - during S_REFILL_WAIT for a miss
                    //
                    // This state only tells the CPU that the data is valid.
                    cpu_ready <= 1'b1;
                    state     <= S_WAIT_LOW;
                end

                // -------------------------------------------------------------
                // STATE 7: S_WAIT_LOW
                // Four-phase handshake completion: wait until the CPU sees cpu_ready
                // and lowers cpu_req. Prevents re-running the same read twice.
                // -------------------------------------------------------------
                S_WAIT_LOW: begin
                    if (!cpu_req) begin
                        state <= S_IDLE;
                    end
                end

                // Safety recovery state in case of an unexpected glitch
                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

endmodule
