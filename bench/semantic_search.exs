# bench/semantic_search.exs
#
# Benchmarks Genieos.Search.semantic_search_adrs/2 against a 500-record corpus.
#
# Prerequisites:
#   - OPENAI_API_KEY set (or EMBEDDING_PROVIDER=ollama with Ollama running)
#   - Database seeded with 500 ADRs that have embeddings
#   - ivfflat index in place (run mix ecto.migrate first)
#
# Run:
#   mix run bench/semantic_search.exs
#
# The result should be documented in BENCHMARKS.md under "Slice 4".

queries = [
  "database migration strategy",
  "authentication and authorization",
  "error handling patterns",
  "deployment configuration",
  "data encryption requirements"
]

Benchee.run(
  %{
    "semantic_search_adrs (limit=10)" => fn query ->
      Genieos.Search.semantic_search_adrs(query, 10)
    end,
    "trigram_fallback_adrs (limit=10)" => fn query ->
      Genieos.Search.trigram_fallback_adrs(query, 10)
    end
  },
  inputs: %{
    "short query" => Enum.at(queries, 0),
    "medium query" => Enum.at(queries, 2)
  },
  time: 10,
  warmup: 2,
  print: [benchmarking: true, configuration: true],
  formatters: [
    Benchee.Formatters.Console
  ]
)
