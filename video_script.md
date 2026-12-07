# 4-Minute Video Script: Direct-Mapped Cache Controller (Design & Simulation)

- **Target Runtime:** 4:00 (~590 spoken words at ~150 WPM)
- **Slides File:** `video_slides_animated.html` *(open in browser, press `F` for fullscreen, press `Space` or `→` at each **`[Click]`** cue)*
- **Scope:** Verilog RTL design & Vivado simulation only (hands off to FPGA implementation at the end)

---

## Slide 1 — Title & Overview (0:00 – 0:30)
**Estimated Duration:** ~30 seconds (~75 words)

> *(Slide 1 open — Title visible)*  
> "Hi everyone! In this video, I'll walk through the Verilog RTL design and simulation of our direct-mapped cache controller.
>
> The goal of this design is to bridge the speed gap between a fast CPU and slow main memory using a hardware cache.
>
> **`[Click]`** *(1 KB card pops in)*  
> Our cache provides 1 kilobyte of direct-mapped storage. It's organized into 64 lines of four 32-bit words each—
>
> **`[Click]`** *(8 States card pops in)*  
> —driven by an 8-state Moore finite state machine.
>
> **`[Click]`** *(9 / 9 Tests Passed card pops in)*  
> And in Vivado simulation, it passed all 9 verification tests with zero errors in both behavioral and post-synthesis timing runs."

---

## Slide 2 — System Architecture (0:30 – 1:15)
**Estimated Duration:** ~45 seconds (~110 words)

> **`[Click]`** *(Advance to Slide 2 — CPU block visible)*  
> "Looking at the system architecture, we start on the left with the CPU interface, driven in simulation by `tb_cache_system.v`. It uses a simple 4-phase handshake—asserting a request, waiting for ready, and then dropping the request to finish each transaction.
>
> **`[Click]`** *(`cache_top.v` & `cache_controller` reveal + CPU wires animate)*  
> Instead of one module encompassing everything, we separated our cache into a control path and a datapath wrapped inside `cache_top.v`. On top, `cache_controller` runs the 8-state FSM, slices the incoming address, and sequences 4-word burst refills on a miss.
>
> **`[Click]`** *(`cache_storage` & internal wires reveal)*  
> Below it, `cache_storage` holds the datapath arrays: 64 lines of four data words, 22-bit tags, and a 1-bit valid flag per line.
>
> **`[Click]`** *(Main Memory & memory wires reveal)*  
> On the right, `main_memory.v` models a slow 4-kilobyte backing store with a 4-cycle read latency."

---

## Slide 3 — 32-Bit Address & Lookup (1:15 – 1:55)
**Estimated Duration:** ~40 seconds (~110 words)

> **`[Click]`** *(Advance to Slide 3 — TAG `[31:10]` visible)*  
> "Next, here's how our 32-bit address breaks down using a 22-6-4 split. The upper 22 bits form the tag, which uniquely identifies the memory block.
>
> **`[Click]`** *(INDEX `[9:4]` & `cache_storage` table reveal)*  
> The next 6 bits—bits 9 down to 4—are the index giving us 64 cache lines, like Line 0 shown here. A lookup hits when that line's valid bit is 1 AND its stored tag matches the incoming tag.
>
> **`[Click]`** *(4-bit OFFSET `[3:0]` card with WORD `[3:2]` & BYTE `[1:0]` reveals, and Word 1 highlights in Line 0)*  
> The bottom 4 bits are the offset, selecting a location within the 16-byte cache line. Inside that offset, bits 3 down to 2 select one of the four 32-bit words—like Word 1 highlighted here—while bits 1 down to 0 identify a byte within that word."

---

## Slide 4 — 8-State Controller FSM (1:55 – 2:45)
**Estimated Duration:** ~50 seconds (~125 words)

> **`[Click]`** *(Advance to Slide 4 — Green Fast Hit Path tracer starts automatically)*  
> "All control logic lives in the 8-state FSM inside `cache_controller.v`.
>
> Watch the top for the hit path: starting in `S_IDLE`, the controller latches `cpu_addr` when `cpu_req` goes high, then checks `lookup_hit` in `S_CHECK`. On a hit, it skips main memory completely, pulses `cpu_ready` for one cycle in `S_RESPOND`, and waits for `cpu_req` to drop in `S_WAIT_LOW`—finishing in just 4 clock cycles.
>
> **`[Click]`** *(Switches tracer to Amber 4-Word Miss Refill loop)*  
> On a miss, the controller aligns the address to the 16-byte line boundary and enters the refill loop: pulsing `mem_req`, stalling in `S_MEM_WAIT` for `mem_ready`, and writing each word in `S_REFILL_WR` across Words 0 through 3.
>
> Separating `S_REFILL_WR` keeps write signals stable before the clock edge, and `S_REFILL_WT` adds a 1-cycle RAM settle state after Word 3—key for passing post-synthesis timing."

---

## Slide 5 — Simulation Waveforms (2:45 – 3:25)
**Estimated Duration:** ~40 seconds (~95 words)

> **`[Click]`** *(Advance to Slide 5 — Cache Hit waveform draws left-to-right)*  
> "Here's how both paths look in our 100-megahertz simulation waveforms.
>
> On top is a cache hit. Once `cpu_req` asserts, the FSM steps cleanly from `IDLE` through `CHECK`, `RESPOND`, and `WAIT_LOW`, pulsing `cache_hit` and `cpu_ready` in just 4 clock cycles—40 nanoseconds.
>
> **`[Click]`** *(Cold Miss & 4-Word Refill waveform draws left-to-right)*  
> Below is a cold miss. You can see four sequential `mem_req` pulses, four `mem_ready` responses from main memory, and four `cache_we` writes loading Words 0, 1, 2, and 3. On the fourth write, the line is marked valid, followed by `cpu_ready`—completing the full refill in 29 cycles, or 290 nanoseconds."

---

## Slide 6 — Verification Results (3:25 – 4:00)
**Estimated Duration:** ~35 seconds (~85 words)

> **`[Click]`** *(Advance to Slide 6 — TEST 1 card pops in)*  
> "To verify everything automatically, our self-checking testbench runs four test suites. Test 1 triggers a cold miss at `0x0000` to refill four words, then immediately hits on the next three words to prove spatial locality.
>
> **`[Click]`** *(TEST 2 card pops in)*  
> Test 2 re-reads `0x0000` to verify temporal locality in 4 cycles.
>
> **`[Click]`** *(TEST 3 card pops in)*  
> Test 3 reads unaligned address `0x0006` to confirm byte-offset masking still hits Word 1.
>
> **`[Click]`** *(TEST 4 card pops in)*  
> Test 4 accesses `0x0400`, colliding on Index 0 with a different tag to verify conflict eviction.
>
> **`[Click]`** *(ALL 9 TESTS PASSED banner pops in)*  
> All 9 tests passed—6 hits, 3 misses, and zero errors—so I'll now hand it off to my teammate for the FPGA implementation."
