# Linked List FIFO

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

Many FIFOs that share one memory, each stored as a linked list, in about 150 lines of SystemVerilog.

Linked lists sound like a software idea, but they work well in hardware too. A FIFO only touches its head and its tail, so nothing ever walks the list, and the design can do a push and a pop in every clock cycle. Any FIFO can use any free slot, so a busy one can borrow the space that idle ones don't need.

**The [interactive guide](https://krtownsend.com/linked_list_fifo/) steps through how it works.** Its source is in [`site/`](site/).

## The design

[`rtl/linked_list_fifo.sv`](rtl/linked_list_fifo.sv) is written to be read. It has five pieces of state:

| Name | What it holds |
| --- | --- |
| `data` | The words of all FIFOs, in one block RAM |
| `link` | For each slot, the next slot in its list |
| `head`, `tail` | The first and last slot of each FIFO |
| `free`, `free_count` | The first free slot, and how many there are |

The free slots are a linked list as well. When a push and a pop happen in the same cycle, the popped slot goes straight to the push, so `link` never needs more than one read and one write per cycle.

### Parameters

| Name | Default | Meaning |
| --- | --- | --- |
| `WIDTH` | 8 | Bits per word |
| `DEPTH` | 32 | Slots in the shared memory, more than `FIFOS`. Any number, not only powers of two. |
| `FIFOS` | 8 | Number of FIFOs, at least 2 |

### Behavior

- All FIFOs together hold `DEPTH - FIFOS` words, because each one keeps an empty slot at its tail.
- In each cycle, one word can be pushed to `push_fifo` and one popped from `pop_fifo`. A popped word is on `q` in the next cycle.
- `full` means that no FIFO can push. `empty` is about `pop_fifo` only. A push while full or a pop while empty is ignored.
- `rst` is synchronous and required. Afterwards, `full` and `empty` stay high for `DEPTH` cycles while the free slots are linked.

## Running it

You need [Verilator](https://verilator.org) 5 for the first two, and [Yosys](https://yosyshq.net/yosys/) or Vivado for the others.

```sh
make sim          # Compare the design with SystemVerilog queues. TRACE=1 writes a waveform to build/.
make lint
make synth_yosys  # Synthesize with Yosys, and check that the data ends up in a block RAM.
make synth        # Synthesize with Vivado, with reports in build/synth/.
```

With 8 FIFOs and 1,024 slots of 32 bits, Vivado 2026.2 reports 1 block RAM, 432 LUTs, 32 registers and about 141 MHz for an Artix-7 200T (-2), before placement.

## A faster version

This design was made for the omega version of a banked multi-port memory. That project, [banked-mpm](https://github.com/kevintownsend/banked-mpm), has a [faster version](https://github.com/kevintownsend/banked-mpm/blob/main/rtl/linked_list_fifo.sv) that reads the head a cycle early and keeps the free slots in a stack. Use that one for speed, and this one to learn how it works.

## License

[Apache 2.0](LICENSE)
