// Runs the checker below on several sizes at once.
module linked_list_fifo_tb;

  logic [4:0] done;

  linked_list_fifo_checker #(.FIFOS(2), .DEPTH(3)) smallest (.done(done[0]));
  linked_list_fifo_checker #(.FIFOS(2), .DEPTH(8)) website (.done(done[1]));
  linked_list_fifo_checker #(.FIFOS(3), .DEPTH(12)) paper (.done(done[2]));
  linked_list_fifo_checker #(.FIFOS(8), .DEPTH(32), .WIDTH(64)) powers_of_two (.done(done[3]));
  linked_list_fifo_checker #(.FIFOS(5), .DEPTH(37)) odd_sizes (.done(done[4]));

`ifdef TRACE
  initial begin
    $dumpfile("build/linked_list_fifo_tb.fst");
    $dumpvars(0, linked_list_fifo_tb);
  end
`endif

  initial begin
    wait (&done);
    $display("Passed");
    $finish();
  end

endmodule // linked_list_fifo_tb

// Compares linked_list_fifo with one SystemVerilog queue per FIFO.
module linked_list_fifo_checker #(
  parameter int WIDTH = 16,
  parameter int DEPTH = 32,
  parameter int FIFOS = 8
) (
  output logic done
);

  localparam int CAPACITY = DEPTH - FIFOS;
  localparam int FIFO_BITS = $clog2(FIFOS);

  logic                 clk = 1'b0;
  logic                 rst = 1'b0;
  logic                 push = 1'b0;
  logic [FIFO_BITS-1:0] push_fifo = '0;
  logic [WIDTH-1:0]     d = '0;
  logic                 full;
  logic                 pop = 1'b0;
  logic [FIFO_BITS-1:0] pop_fifo = '0;
  logic                 empty;
  logic [WIDTH-1:0]     q;

  linked_list_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH), .FIFOS(FIFOS)) dut (.*);

  // Rounded up to a power of two, because Verilator 5.032 empties the queue on pop_front() for other sizes.
  logic [WIDTH-1:0] model[2**FIFO_BITS][$];
  int               words = 0;
  logic             q_valid = 1'b0;
  logic [WIDTH-1:0] q_expected = '0;

  // Situations that the random requests have to reach for the test to mean anything.
  int pushes_while_full = 0;
  int pops_while_empty = 0;
  int pops_with_refused_push = 0;
  int handovers_between = 0;  // Push and pop in the same cycle, for different FIFOs.
  int handovers_within = 0;   // The same, for one FIFO.
  int handovers_last = 0;     // The same, when that FIFO holds only one word.

  // Runs one cycle with these requests and checks every output.
  task automatic cycle(input logic do_push, input int to, input logic do_pop, input int from);
    logic expect_full, expect_empty;

    push = do_push;
    push_fifo = FIFO_BITS'(to);
    d = WIDTH'({$urandom, $urandom});
    pop = do_pop;
    pop_fifo = FIFO_BITS'(from);
    #1;

    expect_full = words == CAPACITY;
    expect_empty = model[pop_fifo].size() == 0;
    if (full !== expect_full) begin
      $fatal(1, "FAILED: %m: full is %b with %0d of %0d words", full, words, CAPACITY);
    end
    if (empty !== expect_empty) begin
      $fatal(1, "FAILED: %m: empty is %b for FIFO %0d with %0d words", empty, from, model[pop_fifo].size());
    end

    if (push && full) pushes_while_full++;
    if (pop && empty) pops_while_empty++;
    if (push && full && pop && !empty) pops_with_refused_push++;
    if (push && !full && pop && !empty) begin
      if (to != from) handovers_between++;
      else handovers_within++;
      if (to == from && model[pop_fifo].size() == 1) handovers_last++;
    end

    // Pop first: a word pushed in this cycle cannot be popped yet.
    if (pop && !expect_empty) begin
      q_expected = model[pop_fifo].pop_front();
      q_valid = 1'b1;
      words--;
    end
    if (push && !expect_full) begin
      model[push_fifo].push_back(d);
      words++;
    end

    clk = 1'b1;
    #1;
    if (q_valid && q !== q_expected) begin
      $fatal(1, "FAILED: %m: q is %h instead of %h", q, q_expected);
    end
    clk = 1'b0;
  endtask

  // Resets the design and checks that it refuses requests until every slot is linked.
  task automatic reset();
    push = 1'b1;
    pop = 1'b1;
    rst = 1'b1;
    for (int i = 0; i <= DEPTH; i++) begin
      #1 clk = 1'b1;
      #1 clk = 1'b0;
      rst = 1'b0;
      #1;
      if (i < DEPTH && !(full && empty)) begin
        $fatal(1, "FAILED: %m: accepts requests %0d cycles after reset", i);
      end
    end
    for (int f = 0; f < FIFOS; f++) begin
      model[f].delete();
    end
    words = 0;
    q_valid = 1'b0;
  endtask

  task automatic random_cycles(input int cycles, input int push_percent, input int pop_percent);
    repeat (cycles) begin
      cycle($urandom_range(99) < push_percent, $urandom_range(FIFOS - 1),
            $urandom_range(99) < pop_percent, $urandom_range(FIFOS - 1));
    end
  endtask

  initial begin
    done = 1'b0;
    reset();

    // Each FIFO in turn takes all of the shared space, and then gives it back.
    for (int f = 0; f < FIFOS; f++) begin
      repeat (CAPACITY + 1) cycle(1'b1, f, 1'b0, f);
      repeat (CAPACITY + 1) cycle(1'b0, f, 1'b1, f);
    end

    // Mostly pushes, then mostly pops, then an even mix. Reset in between, with words still inside.
    repeat (20) begin
      random_cycles(500, 90, 40);
      random_cycles(500, 40, 90);
      random_cycles(500, 50, 50);
      random_cycles(500, 100, 100);
      reset();
    end

    // With room for only one word, the design is always full or empty, so it never does both in one cycle.
    if (pushes_while_full == 0 || pops_while_empty == 0 || pops_with_refused_push == 0
        || (CAPACITY > 1 && (handovers_between == 0 || handovers_within == 0 || handovers_last == 0))) begin
      $fatal(1, "FAILED: %m: the requests missed a situation that should be tested");
    end
    done = 1'b1;
  end

endmodule // linked_list_fifo_checker
