defmodule Genieos.Embeddings.Workers.EmbedSkill do
  @moduledoc """
  Oban worker that generates and stores an embedding for a single Skill.
  Enqueued by `Genieos.Embeddings.Notifier` after every Skill create or update.
  """

  use Oban.Worker, queue: :embeddings, max_attempts: 3

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"skill_id" => skill_id}}) do
    case Genieos.Skills.get_skill(skill_id, authorize?: false) do
      {:ok, skill} ->
        text = "#{skill.name}\n#{skill.description}"

        case Genieos.Embeddings.Client.generate([text]) do
          {:ok, [vector]} ->
            case Genieos.Skills.update_skill_embedding(skill, %{embedding: vector},
                   authorize?: false
                 ) do
              {:ok, _} ->
                :ok

              {:error, error} ->
                Logger.error(
                  "[EmbedSkill] Failed to save embedding for skill_id=#{skill_id}: #{inspect(error)}"
                )

                {:error, error}
            end

          {:error, reason} ->
            Logger.error(
              "[EmbedSkill] Embedding generation failed for skill_id=#{skill_id}: #{inspect(reason)}"
            )

            {:error, reason}
        end

      {:error, %Ash.Error.Query.NotFound{}} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
