# Direct-Mapped Cache Controller (Verilog RTL & Verification)

A modular, synthesizable **1 KB direct-mapped cache controller** written in Verilog, verified in Vivado XSim (both behavioral and post-synthesis timing simulation), along with an animated presentation and narration script.

## Architecture Overview

- **Capacity:** 1 KB (`64` cache lines &times; `4` words/line &times; `32`-bit words = `16` bytes/line)
- **32-Bit Address Split (`22–6–4`):**
  - `[31:10]` — **22-bit Tag** (identifies memory block)
  - `[9:4]` — **6-bit Index** ($2^6 = 64$ cache lines)
  - `[3:0]` — **4-bit Offset** ($2^4 = 16$-byte line: `[3:2]` word offset, `[1:0]` byte offset)
- **Control Path:** 8-state FSM (`S_IDLE`, `S_CHECK`, `S_MEM_REQ`, `S_MEM_WAIT`, `S_REFILL_WRITE`, `S_REFILL_WAIT`, `S_RESPOND`, `S_WAIT_LOW`) with a 4-phase CPU handshake and 4-word burst line refill.
- **Verification (100 MHz):** 9/9 self-checking tests passed (`6` hits, `3` misses, `0` errors) in both behavioral and post-synthesis timing simulation (`4` cycles/hit vs. `29` cycles/cold miss).

## Repository Structure

```text
├── src/
│   ├── rtl/
│   │   ├── cache_top.v              # Top-level wrapper (controller + storage)
│   │   ├── cache_controller.v       # 8-state FSM control path
│   │   ├── cache_memory.v           # Direct-mapped cache_storage arrays
│   │   ├── main_memory.v            # 4 KB backing store model (4-cycle latency)
│   │   ├── cpu_request_generator.v  # Hardware stimulus generator
│   │   └── project_top.v            # Top-level system integration
│   └── sim/
│       └── tb_cache_system.v        # Self-checking testbench (Tests 1–4)
├── video_slides_animated.html       # Interactive 16:9 animated presentation
├── video_script.md                  # Timed 4-minute narration script
├── video_graphics/                  # Static 1920x1080 HD slides (PNG)
└── cache_controller_revised_testbench.xpr
```

## Viewing the Animated Presentation

Open `video_slides_animated.html` in any modern browser:
- **`Space` / `→`** — Next animation step or slide
- **`←`** — Previous step or slide
- **`F`** — Fullscreen
- **`R`** — Replay current slide
- **`A`** — Toggle Auto-Play
