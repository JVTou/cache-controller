`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: 
// Testbench: tb_cache_system
// Revision: 0.03 - Removed redundant Test 2 hits
// ROLE:      Instantiates cache_top + main_memory and runs a self-checking suite
//            testing Cold Misses, Cache Hits, Conflict Evictions, and Counters.
//////////////////////////////////////////////////////////////////////////////////

module tb_cache_system;

    // Parameters matching our system
    localparam integer ADDR_WIDTH   = 32;
    localparam integer DATA_WIDTH   = 32;
    localparam integer NUM_LINES    = 64;
    localparam integer INDEX_BITS   = 6;
    localparam integer MEM_DEPTH    = 1024;
    localparam integer READ_LATENCY = 4;

    // Clock & Reset
    reg                   clk;
    reg                   reset;

    // CPU Stimulus & Response Signals
    reg                   cpu_req;
    reg  [ADDR_WIDTH-1:0] cpu_addr;
    wire [DATA_WIDTH-1:0] cpu_rdata;
    wire                  cpu_ready;

    // Cache Status & Performance Counters
    wire                  cache_hit;
    wire                  cache_miss;
    wire [31:0]           hit_count;
    wire [31:0]           miss_count;
    wire [2:0]            debug_state;

    // Interconnect Wires between Cache and Main Memory
    wire                  mem_req;
    wire [ADDR_WIDTH-1:0] mem_addr;
    wire [DATA_WIDTH-1:0] mem_rdata;
    wire                  mem_ready;

    // Bookkeeping for self-checking task
    integer cycle_counter;
    integer errors;

    // -------------------------------------------------------------------------
    // 1. Instantiate Device Under Test (DUT): cache_top
    // -------------------------------------------------------------------------
    cache_top #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH),
        .NUM_LINES  (NUM_LINES),
        .INDEX_BITS (INDEX_BITS)
    ) u_cache_top (
        .clk         (clk),
        .reset       (reset),
        .cpu_req     (cpu_req),
        .cpu_addr    (cpu_addr),
        .cpu_rdata   (cpu_rdata),
        .cpu_ready   (cpu_ready),
        .cache_hit   (cache_hit),
        .cache_miss  (cache_miss),
        .hit_count   (hit_count),
        .miss_count  (miss_count),
        .debug_state (debug_state),
        .mem_req     (mem_req),
        .mem_addr    (mem_addr),
        .mem_rdata   (mem_rdata),
        .mem_ready   (mem_ready)
    );

    // -------------------------------------------------------------------------
    // 2. Instantiate Backing Store: main_memory
    // -------------------------------------------------------------------------
    main_memory #(
        .ADDR_WIDTH   (ADDR_WIDTH),
        .DATA_WIDTH   (DATA_WIDTH),
        .MEM_DEPTH    (MEM_DEPTH),
        .READ_LATENCY (READ_LATENCY)
    ) u_main_memory (
        .clk       (clk),
        .reset     (reset),
        .mem_req   (mem_req),
        .mem_addr  (mem_addr),
        .mem_rdata (mem_rdata),
        .mem_ready (mem_ready)
    );

    // -------------------------------------------------------------------------
    // 3. Clock Generation (100 MHz -> 10 ns period)
    // -------------------------------------------------------------------------
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Free-running cycle counter to measure latency per transaction
    always @(posedge clk) begin
        if (reset)
            cycle_counter <= 0;
        else
            cycle_counter <= cycle_counter + 1;
    end

    // -------------------------------------------------------------------------
    // 4. Reusable CPU Read Task (Implements 4-Phase Handshake + Auto-Check)
    // -------------------------------------------------------------------------
    task cpu_read;
        input [31:0] addr;
        input [31:0] expected_data;
        input        expect_hit; // 1 = expect HIT, 0 = expect MISS
        integer      start_cycle;
        integer      latency;
        reg          saw_hit;
        reg          saw_miss;
        begin
            saw_hit  = 1'b0;
            saw_miss = 1'b0;

            // Phase 1: Assert request and address on rising clock edge
            @(posedge clk);
            start_cycle = cycle_counter;
            cpu_addr <= addr;
            cpu_req  <= 1'b1;

            // Phase 2: Wait until cpu_ready goes high, recording hit/miss pulses along the way
            while (!cpu_ready) begin
                @(posedge clk);
                if (cache_hit)  saw_hit  = 1'b1;
                if (cache_miss) saw_miss = 1'b1;
            end

            latency = cycle_counter - start_cycle;

            // Verify returned data and hit/miss behavior
            if (cpu_rdata !== expected_data) begin
                $display("[FAIL] Addr 0x%08h | Expected Data: 0x%08h, Got: 0x%08h",
                         addr, expected_data, cpu_rdata);
                errors = errors + 1;
            end
            else if (expect_hit && !saw_hit) begin
                $display("[FAIL] Addr 0x%08h | Expected HIT, but got MISS", addr);
                errors = errors + 1;
            end
            else if (!expect_hit && !saw_miss) begin
                $display("[FAIL] Addr 0x%08h | Expected MISS, but got HIT", addr);
                errors = errors + 1;
            end
            else begin
                $display("[PASS] Addr 0x%08h | Data: 0x%08h | %s | Latency: %0d cycles",
                         addr, cpu_rdata, expect_hit ? "HIT " : "MISS", latency);
            end

            // Phase 3 & 4: Drop cpu_req so FSM exits S_WAIT_LOW back to S_IDLE
            cpu_req <= 1'b0;
            @(posedge clk);
        end
    endtask

    // -------------------------------------------------------------------------
    // 5. Main Stimulus Sequence
    // -------------------------------------------------------------------------
    initial begin
        // Initialize inputs
        reset    = 1'b1;
        cpu_req  = 1'b0;
        cpu_addr = 32'd0;
        errors   = 0;

        // Hold reset for 3 clock cycles
        repeat (3) @(posedge clk);
        reset = 1'b0;
        @(posedge clk);

        $display("=================================================================");
        $display(" Starting Cache Controller Verification");
        $display("=================================================================");

        // --- TEST 1: Cold Misses (Cache starts empty after reset) ---
        // Remember: main_memory initialized word[i] = 32'hA5A5_0000 + i
        $display("\n--- Test 1: Cold Line Refill ---");
        cpu_read(32'h0000_0000, 32'hA5A5_0000, 1'b0); // Word 0: cold miss
        cpu_read(32'h0000_0004, 32'hA5A5_0001, 1'b1); // Word 1: same-line hit
        cpu_read(32'h0000_0008, 32'hA5A5_0002, 1'b1); // Word 2: same-line hit
        cpu_read(32'h0000_000C, 32'hA5A5_0003, 1'b1); // Word 3: same-line hit

        // --- TEST 2: Cache Hit (Re-reading Word 0) ---
        $display("\n--- Test 2: Cache Hit ---");
        cpu_read(32'h0000_0000, 32'hA5A5_0000, 1'b1); // Line 0, Tag 0, Word 0 (HIT)

        // --- TEST 3: Unaligned Byte-Offset Check ---
        // Address 0x0006 selects word 1 because bits [3:2] are 01.
        // Bits [1:0] are ignored for the current full-word-read interface.
        $display("\n--- Test 3: Byte-Offset Masking ---");
        cpu_read(32'h0000_0006, 32'hA5A5_0001, 1'b1); // Line 0, Tag 0, Word 1 (HIT)

        // --- TEST 4: Conflict Miss & Line Eviction ---
        // 64 lines * 16 bytes/line = 1024 bytes (0x400).
        // Address 0x0000_0400 maps to Line 0, Tag 1 -> collides with 0x0000_0000!
        $display("\n--- Test 4: Conflict Miss & Eviction ---");
        cpu_read(32'h0000_0400, 32'hA5A5_0100, 1'b0); // 0x0000 and 0x0400 map to the same cache index.
        cpu_read(32'h0000_0400, 32'hA5A5_0100, 1'b1); // Since each cache line is 16 bytes, 0x0400 is 64 cache lines away:
        cpu_read(32'h0000_0000, 32'hA5A5_0000, 1'b0); // 0x0400 / 16 = 64, which wraps to index 0.

        // --- Final Summary ---
        @(posedge clk);
        $display("\n=================================================================");
        $display(" Simulation Complete | Hits: %0d | Misses: %0d | Errors: %0d",
                 hit_count, miss_count, errors);
        if (errors == 0 && hit_count == 6 && miss_count == 3)
            $display(" RESULT: ALL TESTS PASSED!");
        else
            $display(" RESULT: TESTBENCH FAILED!");
        $display("=================================================================");

        $finish;
    end

endmodule