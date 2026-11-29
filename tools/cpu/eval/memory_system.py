# File: memory_system.py; Spec: cpu-v2 3.7/C11; Clock: host.
# Cache tags and deterministic AXI64 transport used by the block CPU2 testbench.
# Independent IC/DC ports share bytes, but do not arbitrate transactions.
"""Timing descriptor for tb.sv's random_stalls=0, delay_max=0 memory system."""
from collections import deque


# Backend microarchitecture 6.3/7: async write register, then waiting operand capture.
ASYNC_LOAD_RESULT_EDGES = 2


class AsyncWritePort:
    """Backend 7.1: oldest local result wins; register, CQ capture, retire."""

    def __init__(self):
        self.pending = []
        self.last_grant = -1

    def submit(self, record, available, entry):
        self.pending.append((record, available, entry))
        entry[1] = float('inf')

    def edge(self, tick):
        ready = [p for p in self.pending if p[1] <= tick]
        if not ready or self.last_grant == tick:
            return
        winner = min(ready, key=lambda p: p[0].completion_order)
        self.pending.remove(winner)
        record, _, entry = winner
        self.last_grant = tick
        record.async_tick = tick
        record.completion_tick = tick + 1
        entry[1] = tick + 2
        if record.instruction.kind in {'load', 'store'}:
            # Preserve the LSU response convention: R is its registered result,
            # followed by the local waiting operand capture and execution R+2.
            record.response_tick = tick + 1
            record.lsu_ready = tick + 1 + (
                ASYNC_LOAD_RESULT_EDGES if record.instruction.kind == 'load' else 0)

    def cancel_after(self, record):
        self.pending = [p for p in self.pending
                        if p[0].completion_order <= record.completion_order]


class Cache:
    """32 KiB, two ways, 512 sets; invalid-first then the RTL one-bit LRU."""

    def __init__(self):
        self.tags = [[None, None] for _ in range(512)]
        self.dirty = [[False, False] for _ in range(512)]
        self.lru = [0] * 512
        self.misses = 0
        self.writebacks = 0

    def lookup(self, address):
        index, tag = (address >> 5) & 511, address >> 14
        return index, self.tags[index].index(tag) if tag in self.tags[index] else None

    def access(self, address):
        index, way = self.lookup(address)
        extra = 0
        if way is None:
            self.misses += 1
            way = self.tags[index].index(None) if None in self.tags[index] else self.lru[index]
            # Request t: lookup t+1, AR t+2, first R t+4, last R t+7,
            # response t+8. A hit responds t+1: seven additional edges.
            extra = 7
            if self.dirty[index][way]:
                self.writebacks += 1
                # AW, then four (RAM read, W) pairs, B delay and handshake:
                # S_WB_AR -> S_FILL_AR consumes eleven edges.
                extra += 11
            self.tags[index][way] = address >> 14
            self.dirty[index][way] = False
        self.lru[index] = 1 - way
        return extra

    def commit(self, address):
        index, way = self.lookup(address)
        self.dirty[index][way] = True


class MemorySystem:
    """Fixed block-TB memory geometry; cache misses hold the local cache only.

    Backend requests arrive at the AGU edge. Completion-window entries retain
    the existing core hit latency; cache/transport waits extend their ready edge.
    """

    def __init__(self):
        self.icache = Cache()
        self.dcache = Cache()
        self.instruction_until = 0
        self.data_until = 0
        self.requests = deque()
        self.outstanding = []
        self.early_result = None
        self.fill_write = None
        self.async_port = AsyncWritePort()

    def probe(self, record, address, tick, blocked, stores):
        # 5.2: one latest query, issued once; hit is not an ID credit.
        record.early_attempted = True
        hit = (not blocked and tick >= self.data_until and
               self.dcache.lookup(address)[1] is not None and not stores.conflicts(address))
        record.early_failed = not hit
        record.early_load = hit
        if hit:
            self.dcache.access(address)
        self.early_result = (record, address, hit)

    def array_write(self, address):
        # 5.2: writes of either way in the same set invalidate the retained read.
        if self.early_result and (self.early_result[1] >> 5) & 511 == (address >> 5) & 511:
            self.early_result = None

    def fetch(self, address, tick, last_address):
        start = max(tick, self.instruction_until)
        misses = int(bool(self.icache.access(address)))
        if address // 32 != last_address // 32:
            misses += int(bool(self.icache.access(last_address)))
        # Both banks look up together. Two absent lines need two ordered fills,
        # with replay's RAM lookup between them (icache.v replay_w/pipe_use_w).
        self.instruction_until = start + (8 * misses if misses else 1)
        return self.instruction_until

    def submit(self, record, address, request, entry, ready):
        if record.load_credit:
            retained = self.early_result
            if retained and retained[0] is record:
                self.early_result = None
            else:
                record.early_load = False
            if record.early_load:
                record.response_tick = record.issue_tick + 1
                record.lsu_ready = record.response_tick
                entry[1] = max(request + 1, record.response_tick + 1)
                return
            # A failed or invalidated query gets one ordinary access, in EX.
            ready = request + 1
        elif record.instruction.kind == 'load' and record.early_load and (
                self.dcache.lookup(address)[1] is None or request < self.data_until):
            # ID's early probe never allocates a fill. A miss goes through EX's
            # ordinary AGU request on the following edge (dc_early_hit_o).
            record.early_load = False
            request += 1
            ready = max(ready, request + 1)
        self.requests.append((record, address, request, entry, ready))
        self.requests = deque(sorted(self.requests, key=lambda r: r[0].completion_order))
        self.outstanding.append(record)
        record.lsu_ready = float('inf')
        entry[1] = float('inf')

    def edge(self, tick, stores):
        self.async_port.edge(tick)
        if self.fill_write and tick >= self.fill_write[0]:
            self.array_write(self.fill_write[1])
            self.fill_write = None
        self.outstanding = [r for r in self.outstanding if r.lsu_ready > tick]
        if not self.requests or tick < self.data_until:
            return
        record, address, request, entry, ready = self.requests[0]
        if tick < request:
            return
        _, way = self.dcache.lookup(address)
        # dcache.v store_drain_wait_w: misses wait for older stores to drain.
        if way is None and (tick < stores.buffer_until or any(
                r.completion_order < record.completion_order for r, _, _ in stores.entries)):
            return
        self.requests.popleft()
        extra = self.dcache.access(address)
        if extra:
            self.fill_write = (tick + extra, address)
        # Hit-port conflicts are already scheduled by pipe_model's W1/W2 bank
        # rules. Only refill/writeback blocks both an EX and an ID hit query.
        self.data_until = tick + 1 + extra if extra else tick
        response = max(ready, tick + 1) + extra
        # lsu.v fixed_w only delivers a response still in MEM; later loads use
        # S_COMPLETE and the asynchronous port (queued hits and second beats too).
        double_load = (record.instruction.bits & 0x7f == 0x07 and
                       (record.instruction.bits >> 12) & 7 == 3)
        asynchronous = record.instruction.kind in {'load', 'store'} and (
            response > ready or record.lsu_waited or double_load)
        record.lsu_ready = response + ASYNC_LOAD_RESULT_EDGES * (
            asynchronous and record.instruction.kind == 'load')
        record.response_tick = response
        record.asynchronous = asynchronous
        record.result_latency = record.lsu_ready - record.issue_tick
        # The existing completion edge already captures done. Retirement sees it
        # next edge; waiting operand capture must not delay an independent retire.
        entry[1] = response + 1
        if asynchronous and record.completion_entry is not None:
            # The LSU's existing response includes its result-register edge.
            self.async_port.submit(record, response - 1, entry)
            record.response_tick = None
            record.lsu_ready = float('inf')

        self.async_port.edge(tick)

    def cancel_after(self, record):
        self.async_port.cancel_after(record)
        if self.early_result and (self.early_result[0].completion_order >
                                  record.completion_order):
            self.early_result = None
        self.requests = deque(r for r in self.requests
                              if r[0].completion_order <= record.completion_order)
        self.outstanding = [r for r in self.outstanding
                            if r.completion_order <= record.completion_order]

    def invalidate(self):
        self.icache = Cache()

    def statistics(self):
        return dict(memory_icache_misses=self.icache.misses,
                    memory_dcache_misses=self.dcache.misses,
                    memory_writebacks=self.dcache.writebacks)
