`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: 
// Module: cache_storage
// Revision: 0.02 - File Created
// ROLE:   Datapath / Storage block for a Direct-Mapped Cache.
//         Holds the actual data words, address tags, and valid bits.
//         Does NOT make FSM decisions-it simply reports whether a requested
//         address is present (hit) and returns the stored word (rdata).
//////////////////////////////////////////////////////////////////////////////////

module cache_storage #(
    parameter integer DATA_WIDTH = 32,  // Width of each cached word (32 bits = 4 bytes)
    parameter integer NUM_LINES  = 64, // Total number of cache slots/entries (64 lines * 16B = 1 KB)
    parameter integer INDEX_BITS = 6,   // Bits needed to address NUM_LINES: log2(64) = 6
    parameter integer TAG_BITS   = 22   // Upper address bits stored to uniquely identify memory blocks
)(
    input  wire                  clk,
    input  wire                  reset,

    // --- Lookup Interface (Driven by cache_controller) ---
    input  wire [INDEX_BITS-1:0] index,    // Selects which of the 256 cache lines to inspect
    input  wire [TAG_BITS-1:0]   tag_in,   // Upper bits of the CPU's requested address to compare against
    
    input wire [1:0] refill_word_offset, //selects where the incoming memory word is written
    input wire       cache_fill_done, //marks the line valid after word 3 arrives
    input wire [1:0] word_offset, //selects the word returned on a cache lookup
    
    output wire [DATA_WIDTH-1:0] rdata,    // The 32-bit word stored at data_array[index][word_offset]
    output wire                  hit,      // High (1) if the line is valid AND tags match

    // --- Fill / Write Interface (Driven by cache_controller on a cache miss) ---
    input  wire                  cache_we, // Write Enable: when 1, overwrites the selected line on posedge clk
    input  wire [DATA_WIDTH-1:0] wdata     // New 32-bit word fetched from main memory to store in cache
);
    localparam integer WORDS_PER_LINE = 4; //stores 4 words per line
    // -------------------------------------------------------------------------
    // Physical Storage Arrays (14,080 bits total = ~1.72 KB of storage)
    // -------------------------------------------------------------------------
    // 1. Data Array: Holds four 32-bit words for each of the 64 cache lines.
    reg [DATA_WIDTH-1:0] data_array  [0:NUM_LINES-1][0:WORDS_PER_LINE-1];

    // 2. Tag Array: Stores one tag for each complete cache line.
    reg [TAG_BITS-1:0]   tag_array   [0:NUM_LINES-1];

    // 3. Valid Array: Stores one valid bit for each cache line.
    reg                  valid_array [0:NUM_LINES-1];

    integer reset_index; // Loop variable used only during synthesis/simulation to clear valid_array

    // -------------------------------------------------------------------------
    // Combinational Read & Hit Detection Logic
    // -------------------------------------------------------------------------
    // Asynchronous read: As soon as 'index' changes, 'rdata' immediately reflects
    // the contents of that cache line without waiting for a clock edge.
    // (Note: Asynchronous reads synthesize into LUT Distributed RAM rather than Block RAM.)
    assign rdata = data_array[index][word_offset];

    // A cache HIT requires TWO conditions simultaneously:
    //   1. valid_array[index] == 1'b1 (the slot isn't empty/uninitialized)
    //   2. tag_array[index] == tag_in (the slot holds the exact memory block we want, not a colliding address)
    assign hit   = valid_array[index] && (tag_array[index] == tag_in);

    // -------------------------------------------------------------------------
    // Sequential Write & Reset Logic
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            // On reset, we do NOT need to waste hardware clearing data_array or tag_array.
            // Simply setting every valid bit to 0 guarantees no false hits can occur.
            for (reset_index = 0; reset_index < NUM_LINES; reset_index = reset_index + 1) begin
                valid_array[reset_index] <= 1'b0;
            end
        end
        else begin
            // Write one returned memory word into its position within the
            // four-word cache line.
            if (cache_we) begin
                data_array[index][refill_word_offset] <= wdata;
            end

            // Only the final refill word makes the complete line valid.
            if (cache_fill_done) begin
                tag_array[index]   <= tag_in;
                valid_array[index] <= 1'b1;
            end
        end
    end

endmodule
