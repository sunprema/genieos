defmodule Genieos.Repo.Migrations.AddIvfflatIndexes do
  @moduledoc """
  Adds ivfflat approximate nearest-neighbor indexes on the embedding columns
  for ADRs and Skills. These indexes accelerate cosine similarity searches.

  Run this migration AFTER the initial bulk embed of existing records — ivfflat
  builds cluster centroids from the data at index creation time, so the index
  is most effective when the table already contains representative embeddings.
  """

  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    execute(
      "CREATE INDEX IF NOT EXISTS adrs_embedding_ivfflat_idx ON adrs USING ivfflat (embedding vector_cosine_ops) WITH (lists = 100)"
    )

    execute(
      "CREATE INDEX IF NOT EXISTS skills_embedding_ivfflat_idx ON skills USING ivfflat (embedding vector_cosine_ops) WITH (lists = 100)"
    )
  end

  def down do
    execute("DROP INDEX IF EXISTS adrs_embedding_ivfflat_idx")
    execute("DROP INDEX IF EXISTS skills_embedding_ivfflat_idx")
  end
end
