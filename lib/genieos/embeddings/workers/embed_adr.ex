defmodule Genieos.Embeddings.Workers.EmbedADR do
  @moduledoc """
  Oban worker that generates and stores an embedding for a single ADR.
  Enqueued by `Genieos.Embeddings.Notifier` after every ADR create or update.
  """

  use Oban.Worker, queue: :embeddings, max_attempts: 3

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"adr_id" => adr_id}}) do
    case Genieos.Decisions.get_adr(adr_id, authorize?: false) do
      {:ok, adr} ->
        text = "#{adr.title}\n#{adr.decision_statement}\n#{adr.rationale}"

        case Genieos.Embeddings.Client.generate([text]) do
          {:ok, [vector]} ->
            case Genieos.Decisions.update_adr_embedding(adr, %{embedding: vector},
                   authorize?: false
                 ) do
              {:ok, _} ->
                :ok

              {:error, error} ->
                Logger.error(
                  "[EmbedADR] Failed to save embedding for adr_id=#{adr_id}: #{inspect(error)}"
                )

                {:error, error}
            end

          {:error, reason} ->
            Logger.error(
              "[EmbedADR] Embedding generation failed for adr_id=#{adr_id}: #{inspect(reason)}"
            )

            {:error, reason}
        end

      {:error, %Ash.Error.Query.NotFound{}} ->
        # ADR was deleted between enqueue and execution — nothing to do
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
