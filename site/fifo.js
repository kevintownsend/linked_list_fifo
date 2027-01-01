"use strict";
const $ = (id) => document.getElementById(id);

// The same design as rtl/linked_list_fifo.sv, with 8 slots and 2 FIFOs.
const SLOTS = 8, FIFOS = 2;

const start = () => ({
  data: Array(SLOTS).fill(""),
  link: Array.from({ length: SLOTS }, (_, i) => (i + 1) % SLOTS),
  head: [0, 1], tail: [0, 1], free: FIFOS, freeCount: SLOTS - FIFOS, q: "",
  wrote: {}, // What the last cycle changed.
});

// One clock cycle. push is [fifo, word], and pop is a FIFO. Either can be undefined.
function clock(old, push, pop) {
  const s = structuredClone(old);
  const pushOk = !!push && old.freeCount > 0;
  const popOk = pop !== undefined && old.head[pop] !== old.tail[pop];
  const popSlot = popOk ? old.head[pop] : undefined;
  const nextSlot = popOk ? popSlot : old.free;
  const afterNext = old.link[nextSlot];
  s.wrote = {};
  if (popOk) {
    s.q = old.data[popSlot];
    s.head[pop] = afterNext;
  }
  if (pushOk) {
    const slot = old.tail[push[0]];
    s.data[slot] = push[1];
    s.link[slot] = nextSlot;
    s.tail[push[0]] = nextSlot;
    s.wrote = { data: slot, link: slot };
  } else if (popOk) {
    s.link[popSlot] = old.free;
    s.wrote = { link: popSlot };
  }
  if (pushOk && !popOk) { s.free = afterNext; s.freeCount--; }
  if (popOk && !pushOk) { s.free = popSlot; s.freeCount++; }
  return { s, pushOk, popOk };
}

// The slots of a FIFO, ending with its empty one, or the free slots.
function slotsOf(s, f) {
  const list = [f < FIFOS ? s.head[f] : s.free];
  if (f === FIFOS && !s.freeCount) return [];
  while (f < FIFOS ? list.at(-1) !== s.tail[f] : list.length < s.freeCount) list.push(s.link[list.at(-1)]);
  return list;
}

function draw(s, id) {
  const lists = [0, 1, 2].map((f) => slotsOf(s, f));
  const owner = (i) => lists.findIndex((l) => l.includes(i));
  const columns = (cell) => Array.from({ length: SLOTS }, (_, i) => cell(i, owner(i))).join("");
  const color = (f) => (f < FIFOS ? `a${f}` : "free");
  const isLast = (i, f) => lists[f].at(-1) === i;
  const word = (i, f) => (f < FIFOS && !isLast(i, f) ? s.data[i] : "");
  const ptr = (i) => [0, 1].map((f) =>
    (s.head[f] === i ? `<span class="t${f}">head ${f}</span>` : "") + (s.tail[f] === i ? `<span class="t${f}">tail ${f}</span>` : "")).join("") +
    (s.freeCount && s.free === i ? '<span class="tf">free</span>' : "");
  $(`mem${id}`).innerHTML =
    `<thead><tr><th scope="col">Slot</th>${columns((i) => `<th scope="col">${i}</th>`)}</tr></thead><tbody>` +
    `<tr><th scope="row">Word</th>${columns((i, f) => `<td class="${color(f)}${s.wrote.data === i ? " write" : ""}">${word(i, f)}</td>`)}</tr>` +
    // The last slot of a list has no next slot yet.
    `<tr><th scope="row">Next slot</th>${columns((i, f) => `<td class="${color(f)}${s.wrote.link === i ? " write" : ""}">${isLast(i, f) ? "" : s.link[i]}</td>`)}</tr>` +
    `<tr class="ptr"><th scope="row">Pointers</th>${columns((i) => `<td>${ptr(i)}</td>`)}</tr></tbody>`;
  $(`chains${id}`).innerHTML = lists.map((l, f) =>
    `<span>${f < FIFOS ? `FIFO ${f}` : "Free"}</span><div class="chain">` +
    (l.map((i) => `<b class="${f < FIFOS ? (isLast(i, f) ? `gap t${f}` : color(f)) : "free"}">${word(i, f)}<small>${i}</small></b>`).join("→") || "none") +
    "</div>").join("");
  $(`q${id}`).textContent = s.q || "nothing yet";
}

// The guided example. Each step shows the memory after its cycle.
const STEPS = [
  { say: "Each FIFO starts with one empty slot, which is both its head and its tail. The other six slots are linked together in the free list." },
  { push: [0, "K"], say: "Push K to FIFO 0. K goes into the empty slot at the tail, slot 0. Then the FIFO needs a new empty slot, so it takes the first free one, slot 2, and slot 0 now points to it." },
  { push: [1, "X"], say: "Push X to FIFO 1. X goes into slot 1, and the FIFO takes slot 3 from the free list." },
  { push: [0, "L"], say: "Push L to FIFO 0. It goes into slot 2. FIFO 0 now uses slots 0, 2 and 4. They are not neighbors, and they don’t need to be." },
  { pop: 0, say: "Pop FIFO 0. K comes out, and the head moves to the slot that slot 0 pointed to. Slot 0 goes to the front of the free list, by pointing it at the old front, slot 5." },
  { push: [1, "Y"], pop: 0, say: "Push Y to FIFO 1 and pop FIFO 0 in the same cycle. L comes out of slot 2, and FIFO 1 takes that slot over as its new empty one. The free list isn’t touched at all." },
  { push: [1, "Z"], say: "Push Z to FIFO 1. It goes into slot 2. The first free slot is slot 0, so FIFO 1 now runs through slots 1, 3, 2 and 0." },
  { pop: 1, say: "Pop FIFO 1. X comes out first, as it should. The links keep the words in order, no matter where they are stored." },
];
const states = [start()];
for (const { push, pop } of STEPS.slice(1)) states.push(clock(states.at(-1), push, pop).s);

let n = 0;
function show() {
  draw(states[n], "");
  $("cycle").textContent = n ? `After cycle ${n} of ${STEPS.length - 1}` : "Start";
  $("say").textContent = STEPS[n].say;
  $("back").disabled = n === 0;
  $("next").textContent = n === STEPS.length - 1 ? "Start over" : "Next cycle";
}
$("back").onclick = () => { n--; show(); };
$("next").onclick = () => { n = (n + 1) % STEPS.length; show(); };
show();

// The sandbox.
let sandbox, letter;
function reset() {
  sandbox = start();
  letter = 0;
  $("note").textContent = "Choose what to push and pop, then run a cycle.";
  draw(sandbox, "2");
}
const chosen = (name) => {
  const v = document.querySelector(`[name=${name}]:checked`).value;
  return v === "" ? undefined : +v;
};
$("run").onclick = () => {
  const to = chosen("push"), from = chosen("pop");
  const word = String.fromCharCode(65 + letter % 26);
  const r = clock(sandbox, to === undefined ? undefined : [to, word], from);
  const notes = [];
  if (to !== undefined) notes.push(r.pushOk ? `Pushed ${word} to FIFO ${to}.` : "No free slots, so the push was ignored.");
  if (from !== undefined) notes.push(r.popOk ? `Popped ${r.s.q} from FIFO ${from}.` : `FIFO ${from} was empty, so the pop was ignored.`);
  if (r.pushOk && r.popOk) notes.push(`Slot ${sandbox.head[from]} went straight from the pop to the push.`);
  if (r.pushOk) letter++;
  sandbox = r.s;
  $("note").textContent = notes.join(" ") || "Nothing happened in this cycle.";
  draw(sandbox, "2");
};
$("reset").onclick = reset;
reset();
