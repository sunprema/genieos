defmodule Genieos.Embeddings.Notifier do
  @moduledoc """
  Ash notifier that enqueues an embedding worker after every create or update
  on ADR and Skill resources. Does not fire for the `:update_embedding` action
  itself (to prevent infinite re-embedding loops).
  """

  use Ash.Notifier

  @audited_resources [Genieos.Decisions.ADR, Genieos.Skills.Skill]

  def notify(%Ash.Notifier.Notification{
        resource: resource,
        action: %{type: action_type, name: action_name},
        data: data
      })
      when action_type in [:create, :update] and action_name != :update_embedding do
    if resource in @audited_resources do
      job = build_job(resource, data.id)
      Oban.insert(job)
    end

    :ok
  end

  def notify(_), do: :ok

  defp build_job(Genieos.Decisions.ADR, id) do
    Genieos.Embeddings.Workers.EmbedADR.new(%{adr_id: id})
  end

  defp build_job(Genieos.Skills.Skill, id) do
    Genieos.Embeddings.Workers.EmbedSkill.new(%{skill_id: id})
  end
end
