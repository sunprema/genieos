defmodule Genieos.Search do
  @moduledoc """
  Semantic and text-based search over ADRs and Skills.

  Cosine similarity queries use raw Ecto with pgvector `<=>` operator — the only
  place in this codebase where raw Ecto.Repo calls are permitted (rule 4.1 exception).
  """

  import Ecto.Query

  @conflict_threshold 0.82
  @default_limit 10

  @doc """
  Semantic search over ADRs. Returns a list of maps with ADR fields plus
  `:similarity_score` (0.0–1.0, higher = more similar).

  Falls back to `trigram_fallback_adrs/2` and returns `{:degraded, results, reason}`
  when the embedding client fails.
  """
  def semantic_search_adrs(query_string, limit \\ @default_limit) do
    case Genieos.Embeddings.Client.generate([query_string]) do
      {:ok, [vector]} ->
        {:ok, ash_vector} = Ash.Vector.new(vector)

        results =
          from(a in "adrs",
            select: %{
              id: type(a.id, :binary_id),
              title: a.title,
              decision_statement: a.decision_statement,
              rationale: a.rationale,
              status: a.status,
              author: a.author,
              locked: a.locked,
              similarity_score: fragment("1.0 - (embedding <=> ?)", ^ash_vector)
            },
            where: not is_nil(a.embedding) and a.status != "deprecated",
            order_by: fragment("embedding <=> ?", ^ash_vector),
            limit: ^limit
          )
          |> Genieos.Repo.all()

        {:ok, results}

      {:error, reason} ->
        {:degraded, trigram_fallback_adrs(query_string, limit), reason}
    end
  end

  @doc """
  Semantic search over Skills. Returns a list of maps with Skill fields plus
  `:similarity_score`.
  """
  def semantic_search_skills(query_string, limit \\ @default_limit) do
    case Genieos.Embeddings.Client.generate([query_string]) do
      {:ok, [vector]} ->
        {:ok, ash_vector} = Ash.Vector.new(vector)

        results =
          from(s in "skills",
            select: %{
              id: type(s.id, :binary_id),
              name: s.name,
              description: s.description,
              version: s.version,
              status: s.status,
              risk: s.risk,
              execution_type: s.execution_type,
              similarity_score: fragment("1.0 - (embedding <=> ?)", ^ash_vector)
            },
            where: not is_nil(s.embedding) and s.status != "rejected",
            order_by: fragment("embedding <=> ?", ^ash_vector),
            limit: ^limit
          )
          |> Genieos.Repo.all()

        {:ok, results}

      {:error, reason} ->
        {:degraded, [], reason}
    end
  end

  @doc """
  Checks whether an ADR being authored conflicts with existing accepted ADRs.
  Returns the top-5 results from `semantic_search_adrs/2` where
  `similarity_score > #{@conflict_threshold}`.

  Never raises — returns `[]` on any error.
  """
  def conflict_check(%{title: title, decision_statement: decision_statement}) do
    query_text = "#{title}\n#{decision_statement}"

    case semantic_search_adrs(query_text, 5) do
      {:ok, results} ->
        Enum.filter(results, &(&1.similarity_score > @conflict_threshold))

      {:degraded, results, _reason} ->
        results
    end
  end

  @doc """
  Text-based trigram fallback search for ADRs using the `pg_trgm` extension.
  Used when the embedding service is unavailable (graceful degradation).
  """
  def trigram_fallback_adrs(query_string, limit \\ @default_limit) do
    from(a in "adrs",
      select: %{
        id: type(a.id, :binary_id),
        title: a.title,
        decision_statement: a.decision_statement,
        rationale: a.rationale,
        status: a.status,
        author: a.author,
        locked: a.locked,
        similarity_score:
          fragment(
            "greatest(similarity(title, ?), similarity(decision_statement, ?))",
            ^query_string,
            ^query_string
          )
      },
      where:
        a.status != "deprecated" and
          fragment(
            "similarity(title, ?) > 0.1 OR similarity(decision_statement, ?) > 0.1",
            ^query_string,
            ^query_string
          ),
      order_by: [
        desc:
          fragment(
            "greatest(similarity(title, ?), similarity(decision_statement, ?))",
            ^query_string,
            ^query_string
          )
      ],
      limit: ^limit
    )
    |> Genieos.Repo.all()
  end
end
