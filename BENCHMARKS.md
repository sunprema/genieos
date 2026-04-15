# BENCHMARKS.md

Validated latency results for all `[PERF]` items. Each entry records the date,
corpus size, hardware, and raw Benchee/criterion output. A `[PERF]` ROADMAP item
may not be checked off until its result appears here.

---

## Slice 4 — Semantic search latency

**Target:** `Genieos.Search.semantic_search_adrs/2` returns in < 50ms p99 for a
500-record corpus (records with pre-seeded embeddings, ivfflat index in place).

**Status:** Not yet measured — requires a live OpenAI API key and a seeded
500-record corpus. Run with:

```bash
mix run bench/semantic_search.exs
```

The benchmark script at `bench/semantic_search.exs` should:
1. Seed 500 ADRs with real embeddings (or use pre-generated fixture vectors)
2. Run `Genieos.Search.semantic_search_adrs("test query", 10)` via Benchee
3. Report p50/p99 latencies and document the result here

| Date | Corpus | Hardware | p50 | p99 | Pass? |
| ---- | ------ | -------- | --- | --- | ----- |
| —    | —      | —        | —   | —   | —     |

---

## Slice 5 — NIF graph traversal latency

**Target:** `Genieos.Graph.get_edges_for_skill/1` returns in < 5ms for a graph
with 10,000 nodes and 50,000 edges.

**Status:** Not yet measured — requires Rust criterion benchmark.

```bash
cd native/genieos_graph && cargo bench
```

| Date | Nodes  | Edges  | Hardware | p50 | p99 | Pass? |
| ---- | ------ | ------ | -------- | --- | --- | ----- |
| —    | —      | —      | —        | —   | —   | —     |

---

## Slice 12 — End-to-end MCP execute latency

**Target:** p95 < 100ms including query embedding for `genieos/execute_skill`.

**Status:** Not yet measured — requires smoke test stack and live embeddings.

| Date | Corpus | Hardware | p50 | p95 | Pass? |
| ---- | ------ | -------- | --- | --- | ----- |
| —    | —      | —        | —   | —   | —     |
