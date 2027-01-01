// Several FIFOs that share one memory, each stored as a linked list.
//
// Every slot of the memory is always in exactly one list: one of the FIFOs, or the list of free slots. Each
// FIFO owns one empty slot at its tail, where its next word will go, so DEPTH - FIFOS words fit in total.
//
// In each cycle, one word can be pushed to any FIFO and one can be popped from any FIFO. A popped word is on q
// in the next cycle. A push while full or a pop while empty is ignored.
//
// After rst, the design needs DEPTH cycles to link the free slots. Until then, full and empty are both high.
module linked_list_fifo #(
  parameter int WIDTH = 8,
  parameter int DEPTH = 32,  // Slots in the shared memory. Does not have to be a power of two.
  parameter int FIFOS = 8    // At least 2.
) (
  input  logic                     clk,
  input  logic                     rst,
  input  logic                     push,
  input  logic [$clog2(FIFOS)-1:0] push_fifo,
  input  logic [WIDTH-1:0]         d,
  output logic                     full,       // No free slots, for any FIFO.
  input  logic                     pop,
  input  logic [$clog2(FIFOS)-1:0] pop_fifo,
  output logic                     empty,      // Whether pop_fifo is empty.
  output logic [WIDTH-1:0]         q
);

  localparam int SLOT_BITS = $clog2(DEPTH);
  localparam int FIFO_BITS = $clog2(FIFOS);
  localparam int COUNT_BITS = $clog2(DEPTH + 1);

  if (FIFOS < 2 || DEPTH <= FIFOS) begin : gen_check
    $error("linked_list_fifo needs FIFOS >= 2 and DEPTH > FIFOS");
  end

  // The shared memory, and for each slot, which slot comes next in its list.
  logic [WIDTH-1:0]     data[DEPTH];
  logic [SLOT_BITS-1:0] link[DEPTH];

  // The first and last slot of each FIFO. The last one is the empty slot.
  logic [SLOT_BITS-1:0] head[FIFOS];
  logic [SLOT_BITS-1:0] tail[FIFOS];

  // The first free slot, and how many there are.
  logic [SLOT_BITS-1:0]  free;
  logic [COUNT_BITS-1:0] free_count;

  logic                 init;
  logic [SLOT_BITS-1:0] init_slot;

  logic                 push_ok;
  logic                 pop_ok;
  logic [SLOT_BITS-1:0] push_slot;
  logic [SLOT_BITS-1:0] pop_slot;
  logic [SLOT_BITS-1:0] next_slot;
  logic [SLOT_BITS-1:0] after_next;

  assign push_slot = tail[push_fifo];
  assign pop_slot = head[pop_fifo];

  assign full = init || free_count == '0;
  assign empty = init || pop_slot == tail[pop_fifo];
  assign push_ok = push && !full;
  assign pop_ok = pop && !empty;

  // The slot that changes lists. A pop empties one, and a push in the same cycle takes it over directly.
  // Otherwise, a push takes the first free slot.
  assign next_slot = pop_ok ? pop_slot : free;
  assign after_next = link[next_slot];

  // The data memory has one write port and one read port, so it fits a block RAM.
  always_ff @(posedge clk) begin
    if (push_ok) begin
      data[push_slot] <= d;
    end
    if (pop_ok) begin
      q <= data[pop_slot];
    end
  end

  // The link memory needs only one write per cycle too.
  logic                 link_we;
  logic [SLOT_BITS-1:0] link_addr;
  logic [SLOT_BITS-1:0] link_d;

  always_comb begin
    if (init) begin
      // Link every slot to the one after it.
      link_we = 1'b1;
      link_addr = init_slot;
      link_d = init_slot + 1'b1;
    end else if (push_ok) begin
      // Append a new empty slot to the FIFO.
      link_we = 1'b1;
      link_addr = push_slot;
      link_d = next_slot;
    end else begin
      // Put the popped slot at the front of the free list.
      link_we = pop_ok;
      link_addr = pop_slot;
      link_d = free;
    end
  end

  always_ff @(posedge clk) begin
    if (link_we) begin
      link[link_addr] <= link_d;
    end
  end

  // FIFO i starts with slot i as its empty slot.
  always_ff @(posedge clk) begin
    if (init) begin
      if (int'(init_slot) < FIFOS) begin
        head[FIFO_BITS'(init_slot)] <= init_slot;
      end
    end else if (pop_ok) begin
      head[pop_fifo] <= after_next;
    end
  end

  always_ff @(posedge clk) begin
    if (init) begin
      if (int'(init_slot) < FIFOS) begin
        tail[FIFO_BITS'(init_slot)] <= init_slot;
      end
    end else if (push_ok) begin
      tail[push_fifo] <= next_slot;
    end
  end

  // The other slots start out free.
  always_ff @(posedge clk) begin
    if (rst) begin
      free <= SLOT_BITS'(FIFOS);
      free_count <= COUNT_BITS'(DEPTH - FIFOS);
    end else if (push_ok && !pop_ok) begin
      free <= after_next;
      free_count <= free_count - 1'b1;
    end else if (pop_ok && !push_ok) begin
      free <= pop_slot;
      free_count <= free_count + 1'b1;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      init <= 1'b1;
      init_slot <= '0;
    end else if (init) begin
      init <= int'(init_slot) != DEPTH - 1;
      init_slot <= init_slot + 1'b1;
    end
  end

endmodule // linked_list_fifo
