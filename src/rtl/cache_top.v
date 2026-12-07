`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: 
// Module: cache_top
// Revision: 0.02 - File Created
// ROLE:   Top-level structural wrapper.
//         Instantiates cache_controller (FSM) and cache_storage (arrays) and
//         connects them with internal wires. Exposes the exact same external
//         CPU and Main Memory ports as the original monolithic module.
//////////////////////////////////////////////////////////////////////////////////

module cache_top #(
    parameter integer ADDR_WIDTH = 32,  // 32-bit system address bus
    parameter integer DATA_WIDTH = 32,  // 32-bit data word width
    parameter integer NUM_LINES  = 64, // 64 cache lines -> 64 * 16B = 1 KB cache capacity
    parameter integer INDEX_BITS = 6    // log2(64) = 6 ; 2^6 = 64 lines for index
)(
    input  wire                  clk,
    input  wire                  reset,

    // --- External CPU Interface ---
    input  wire                  cpu_req,
    input  wire [ADDR_WIDTH-1:0] cpu_addr,
    output wire [DATA_WIDTH-1:0] cpu_rdata,
    output wire                  cpu_ready,

    // --- External Status & Debug Outputs ---
    output wire                  cache_hit,
    output wire                  cache_miss,
    output wire [31:0]           hit_count,
    output wire [31:0]           miss_count,
    output wire [2:0]            debug_state,

    // --- External Main Memory Interface ---
    output wire                  mem_req,
    output wire [ADDR_WIDTH-1:0] mem_addr,
    input  wire [DATA_WIDTH-1:0] mem_rdata,
    input  wire                  mem_ready
);

    // Derived address geometry parameters passed down to sub-modules
    localparam integer WORDS_PER_LINE = 4; //four 32-bit words per cache line
    localparam integer WORD_OFFSET_BITS = $clog2(WORDS_PER_LINE); //log2(4) = 2   
    localparam integer BYTE_OFFSET_BITS = $clog2(DATA_WIDTH / 8); //log2(32/8) = 2
    localparam integer LINE_OFFSET_BITS = WORD_OFFSET_BITS + BYTE_OFFSET_BITS; // 2+2 = 4-bit line offset
    localparam integer TAG_BITS = ADDR_WIDTH - INDEX_BITS - LINE_OFFSET_BITS; // 32 - 6 - 4 = 22 bits


    // -------------------------------------------------------------------------
    // Internal Interconnect Wires (Connecting Controller <-> Storage)
    // -------------------------------------------------------------------------
    wire [INDEX_BITS-1:0] cache_index; // Controller -> Storage: which line (0..63) to access
    wire [TAG_BITS-1:0]   cache_tag;   // Controller -> Storage: 22-bit tag to match or write
    wire                  cache_we;    // Controller -> Storage: write enable strobe on miss refill
    wire [DATA_WIDTH-1:0] cache_wdata; // Controller -> Storage: 32-bit word from main memory
    wire [DATA_WIDTH-1:0] cache_rdata; // Storage -> Controller: 32-bit word read from cache
    wire                  lookup_hit;  // Storage -> Controller: 1 if valid & tag matched, 0 otherwise
    wire [1:0] word_offset; // Selects the CPU-requested word during a cache lookup.
    wire [1:0] refill_word_offset; // Selects which word is currently being written during a refill.
    wire cache_fill_done; // Indicates that all four words of the cache line have arrived.
    
    // -------------------------------------------------------------------------
    // Instantiate Control Path (FSM & Handshake Logic)
    // -------------------------------------------------------------------------
    cache_controller #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH),
        .INDEX_BITS (INDEX_BITS),
        .TAG_BITS   (TAG_BITS)
    ) u_controller (
        .clk         (clk),
        .reset       (reset),

        // CPU side
        .cpu_req     (cpu_req),
        .cpu_addr    (cpu_addr),
        .cpu_rdata   (cpu_rdata),
        .cpu_ready   (cpu_ready),

        // Status / Debug
        .cache_hit   (cache_hit),
        .cache_miss  (cache_miss),
        .hit_count   (hit_count),
        .miss_count  (miss_count),
        .debug_state (debug_state),

        // Main Memory side
        .mem_req     (mem_req),
        .mem_addr    (mem_addr),
        .mem_rdata   (mem_rdata),
        .mem_ready   (mem_ready),

        // Internal connection to cache_storage
        .cache_index (cache_index),
        .cache_tag   (cache_tag),
        .cache_we    (cache_we),
        .cache_wdata (cache_wdata),
        .cache_rdata (cache_rdata),
        .lookup_hit  (lookup_hit),
        
        .word_offset        (word_offset),
        .refill_word_offset (refill_word_offset),
        .cache_fill_done    (cache_fill_done)
    );

    // -------------------------------------------------------------------------
    // Instantiate Datapath (Memory Arrays & Tag Comparator)
    // -------------------------------------------------------------------------
    cache_storage #(
        .DATA_WIDTH (DATA_WIDTH),
        .NUM_LINES  (NUM_LINES),
        .INDEX_BITS (INDEX_BITS),
        .TAG_BITS   (TAG_BITS)
    ) u_storage (
        .clk      (clk),
        .reset    (reset),

        // Lookup ports
        .index    (cache_index),
        .tag_in   (cache_tag),
        .rdata    (cache_rdata),
        .hit      (lookup_hit),

        // Write / Refill ports
        .cache_we (cache_we),
        .wdata    (cache_wdata),
        
        // Lookup word selection
        .word_offset        (word_offset),
        // Refill word selection and completion signal
        .refill_word_offset (refill_word_offset),
        .cache_fill_done    (cache_fill_done)        
    );

endmodule
