`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: 
// Module: project_top
// Revision: 0.02 - File Created
// ROLE:   
//////////////////////////////////////////////////////////////////////////////////

module project_top (
    input  wire        clk,
    input  wire        reset,

    // Temporary CPU request interface
    // Later driven by cpu_request_generator
    input  wire        cpu_req,
    input  wire [31:0] cpu_addr,

    output wire [31:0] cpu_rdata,
    output wire        cpu_ready,

    // Cache status/debug outputs
    output wire        cache_hit,
    output wire        cache_miss,
    output wire [31:0] hit_count,
    output wire [31:0] miss_count,
    output wire [3:0]  debug_state
);

    // Cache-to-memory interface
    wire        mem_req;
    wire [31:0] mem_addr;
    wire [31:0] mem_rdata;
    wire        mem_ready;

    /*
     * Cache
     */
    cache_top u_cache_top (
        .clk        (clk),
        .reset      (reset),

        .cpu_req    (cpu_req),
        .cpu_addr   (cpu_addr),
        .cpu_rdata  (cpu_rdata),
        .cpu_ready  (cpu_ready),

        .cache_hit  (cache_hit),
        .cache_miss (cache_miss),
        .hit_count  (hit_count),
        .miss_count (miss_count),
        .debug_state(debug_state),

        .mem_req    (mem_req),
        .mem_addr   (mem_addr),
        .mem_rdata  (mem_rdata),
        .mem_ready  (mem_ready)
    );

    /*
     * Main memory
     */
    main_memory u_main_memory (
        .clk       (clk),
        .reset     (reset),

        .mem_req   (mem_req),
        .mem_addr  (mem_addr),
        .mem_rdata (mem_rdata),
        .mem_ready (mem_ready)
    );
    
    
    //CPU Request interface
    wire        gen_cpu_req;
    wire [31:0] gen_cpu_addr;
    wire [31:0] gen_cpu_rdata;
    wire        gen_cpu_ready;
    wire        gen_done;
    wire        gen_error;
    
    cpu_request_generator u_cpu_request_generator (
        .clk        (clk),
        .reset      (reset),
    
        .cpu_req    (gen_cpu_req),
        .cpu_addr   (gen_cpu_addr),
        .cpu_rdata  (gen_cpu_rdata),
        .cpu_ready  (gen_cpu_ready),
    
        .cache_hit  (cache_hit),
        .cache_miss (cache_miss),
    
        .done       (gen_done),
        .error      (gen_error)
    );

endmodule