defmodule Genieos.SearchTest do
  use Genieos.DataCase, async: true

  import Genieos.Test.Factories

  # Unit vectors used to construct controlled similarity scenarios.
  # All have magnitude = 1.0 so cosine distance is exact.
  @dim 1536

  # Points along the first axis — identical → cosine similarity = 1.0
  @unit_e1 [1.0 | List.duplicate(0.0, @dim - 1)]

  # Small angle from e1 — cosine similarity ≈ 0.95 (above 0.82 threshold)
  @near_e1 [0.9507, 0.3100 | List.duplicate(0.0, @dim - 2)]

  # Orthogonal to e1 — cosine similarity = 0.0 (below 0.82 threshold)
  @ortho_e1 [0.0, 1.0 | List.duplicate(0.0, @dim - 2)]

  # ── conflict_check ────────────────────────────────────────────────────────

  describe "conflict_check/1" do
    test "surfaces semantically similar ADRs above the threshold" do
      similar_adr = seed_proposed_adr!("Use Ash Framework for data access")
      distant_adr = seed_proposed_adr!("Deploy infrastructure with Terraform")

      # Seed embeddings directly — bypasses the async Oban worker
      {:ok, _} =
        Genieos.Decisions.update_adr_embedding(similar_adr, %{embedding: @near_e1},
          authorize?: false
        )

      {:ok, _} =
        Genieos.Decisions.update_adr_embedding(distant_adr, %{embedding: @ortho_e1},
          authorize?: false
        )

      # Mock: query text returns the unit vector closest to @near_e1
      Genieos.Embeddings.TestClient.setup(fn _text -> @unit_e1 end)

      conflicts =
        Genieos.Search.conflict_check(%{
          title: "Adopt Ash as data layer",
          decision_statement: "We will use Ash Framework for all database operations."
        })

      conflict_ids = Enum.map(conflicts, & &1.id)
      assert similar_adr.id in conflict_ids
      refute distant_adr.id in conflict_ids
    end

    test "returns empty list when no ADRs are above the threshold" do
      unrelated_adr = seed_proposed_adr!("Configure CI/CD pipelines")

      {:ok, _} =
        Genieos.Decisions.update_adr_embedding(unrelated_adr, %{embedding: @ortho_e1},
          authorize?: false
        )

      Genieos.Embeddings.TestClient.setup(fn _text -> @unit_e1 end)

      conflicts =
        Genieos.Search.conflict_check(%{
          title: "Completely unrelated decision",
          decision_statement: "This has nothing to do with the seeded ADR."
        })

      assert conflicts == []
    end

    test "returns empty list when no ADRs have embeddings yet" do
      seed_proposed_adr!("ADR with no embedding")

      Genieos.Embeddings.TestClient.setup(fn _text -> @unit_e1 end)

      conflicts =
        Genieos.Search.conflict_check(%{
          title: "Any title",
          decision_statement: "Any statement."
        })

      assert conflicts == []
    end

    test "falls back gracefully when embedding client fails" do
      seed_proposed_adr!("Some ADR")

      Genieos.Embeddings.TestClient.setup_error("API unavailable")

      # Should not raise — falls back to trigram (returns results, not [])
      result =
        Genieos.Search.conflict_check(%{
          title: "Some ADR",
          decision_statement: "Some statement."
        })

      assert is_list(result)
    end

    test "excludes deprecated ADRs from conflict results" do
      deprecated_adr = seed_proposed_adr!("Use Ash Framework deprecated")

      {:ok, _} =
        Genieos.Decisions.update_adr_embedding(deprecated_adr, %{embedding: @near_e1},
          authorize?: false
        )

      # Soft-delete the ADR
      {:ok, _} =
        Genieos.Decisions.destroy_adr(deprecated_adr, actor: %{id: "u1", role: :senior_architect})

      Genieos.Embeddings.TestClient.setup(fn _text -> @unit_e1 end)

      conflicts =
        Genieos.Search.conflict_check(%{
          title: "Use Ash for data access",
          decision_statement: "We will use Ash Framework."
        })

      refute Enum.any?(conflicts, &(&1.id == deprecated_adr.id))
    end
  end

  # ── semantic_search_adrs ──────────────────────────────────────────────────

  describe "semantic_search_adrs/2" do
    test "returns ADRs ordered by similarity" do
      close_adr = seed_proposed_adr!("Close match ADR")
      far_adr = seed_proposed_adr!("Far match ADR")

      {:ok, _} =
        Genieos.Decisions.update_adr_embedding(close_adr, %{embedding: @near_e1},
          authorize?: false
        )

      {:ok, _} =
        Genieos.Decisions.update_adr_embedding(far_adr, %{embedding: @ortho_e1},
          authorize?: false
        )

      Genieos.Embeddings.TestClient.setup(fn _text -> @unit_e1 end)

      assert {:ok, results} = Genieos.Search.semantic_search_adrs("query", 10)

      scored = Enum.filter(results, &(&1.id in [close_adr.id, far_adr.id]))
      [first, second] = Enum.sort_by(scored, & &1.similarity_score, :desc)

      assert first.id == close_adr.id
      assert second.id == far_adr.id
      assert first.similarity_score > second.similarity_score
    end

    test "returns {:degraded, results, reason} when embedding client fails" do
      Genieos.Embeddings.TestClient.setup_error("network error")

      assert {:degraded, _results, reason} = Genieos.Search.semantic_search_adrs("query")
      assert reason == "network error"
    end
  end

  # ── trigram_fallback_adrs ─────────────────────────────────────────────────

  describe "trigram_fallback_adrs/2" do
    test "returns ADRs matching text similarity" do
      matching_adr = seed_proposed_adr!("Use PostgreSQL for persistence layer")
      _unrelated = seed_proposed_adr!("Configure Kubernetes deployments")

      results = Genieos.Search.trigram_fallback_adrs("PostgreSQL database", 10)

      ids = Enum.map(results, & &1.id)
      assert matching_adr.id in ids
    end

    test "returns empty list when no ADRs match" do
      seed_proposed_adr!("Use Ash Framework for data access")

      results = Genieos.Search.trigram_fallback_adrs("zzyzx xyzzy quux", 10)
      assert results == []
    end
  end
end
