defmodule Genieos.MCP.Handlers.QueryDecisions do
  @moduledoc """
  `genieos/query_decisions` — returns accepted ADRs, optionally filtered by
  `module` or `tags`. Uses semantic search when a `query` string is provided.
  """

  @behaviour Genieos.MCP.Handler

  require Ash.Query

  @impl true
  def handle(params, _agent) do
    query_string = params["query"]
    module_filter = params["module"]
    tags_filter = params["tags"]

    start_time = System.monotonic_time(:millisecond)

    {result, warning} =
      if query_string && String.trim(query_string) != "" do
        semantic_search(query_string, module_filter, tags_filter)
      else
        {structured_query(module_filter, tags_filter), nil}
      end

    latency_ms = System.monotonic_time(:millisecond) - start_time

    case result do
      {:ok, adrs} ->
        response = %{
          adrs: Enum.map(adrs, &format_adr/1),
          count: length(adrs),
          latency_ms: latency_ms
        }

        response = if warning, do: Map.put(response, :warning, warning), else: response
        {:ok, response}

      {:error, reason} ->
        {:error, -32_602, "Query failed: #{inspect(reason)}"}
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp semantic_search(query_string, module_filter, tags_filter) do
    case Genieos.Search.semantic_search_adrs(query_string) do
      {:ok, results} ->
        filtered = filter_results(results, module_filter, tags_filter)
        {{:ok, filtered}, nil}

      {:degraded, results, _reason} ->
        filtered = filter_results(results, module_filter, tags_filter)
        {{:ok, filtered}, "semantic search degraded — using text fallback"}
    end
  end

  defp structured_query(module_filter, tags_filter) do
    query =
      Genieos.Decisions.ADR
      |> Ash.Query.filter(status == :accepted)

    query =
      if module_filter do
        Ash.Query.filter(query, module == ^module_filter)
      else
        query
      end

    Ash.read(query, authorize?: false)
    |> case do
      {:ok, adrs} ->
        filtered =
          if tags_filter && tags_filter != [] do
            tags = List.wrap(tags_filter)
            Enum.filter(adrs, fn adr -> Enum.any?(tags, &(&1 in (adr.tags || []))) end)
          else
            adrs
          end

        {:ok, filtered}

      error ->
        error
    end
  end

  defp filter_results(results, nil, nil), do: results
  defp filter_results(results, nil, []), do: results

  defp filter_results(results, module_filter, tags_filter) do
    results
    |> then(fn r ->
      if module_filter, do: Enum.filter(r, &(Map.get(&1, :module) == module_filter)), else: r
    end)
    |> then(fn r ->
      if tags_filter && tags_filter != [] do
        tags = List.wrap(tags_filter)
        Enum.filter(r, fn adr -> Enum.any?(tags, &(&1 in (Map.get(adr, :tags) || []))) end)
      else
        r
      end
    end)
  end

  defp format_adr(adr) do
    %{
      id: Map.get(adr, :id),
      title: Map.get(adr, :title),
      status: Map.get(adr, :status),
      decision_statement: Map.get(adr, :decision_statement),
      rationale: Map.get(adr, :rationale),
      module: Map.get(adr, :module),
      tags: Map.get(adr, :tags, []),
      locked: Map.get(adr, :locked, false)
    }
  end
end
