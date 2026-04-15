defmodule Genieos.Audit.Notifier do
  use Ash.Notifier

  require Logger

  @audited_resources [Genieos.Decisions.ADR, Genieos.Skills.Skill]

  def notify(%Ash.Notifier.Notification{
        resource: resource,
        action: %{type: action_type},
        data: data,
        actor: actor
      })
      when action_type in [:create, :update, :destroy] do
    if resource in @audited_resources do
      attrs = %{
        agent_id: extract_agent_id(actor),
        action: action_type_to_audit_action(action_type),
        target_id: data.id,
        target_type: resource_to_target_type(resource),
        outcome: :followed,
        governed_by: []
      }

      Task.start(fn -> Genieos.Audit.log(attrs) end)
    end

    :ok
  end

  def notify(_), do: :ok

  # Map Ash action types to the audit action enum
  defp action_type_to_audit_action(:create), do: :propose
  defp action_type_to_audit_action(_), do: :execute

  # Map resource modules to audit target types
  defp resource_to_target_type(Genieos.Decisions.ADR), do: :adr
  defp resource_to_target_type(Genieos.Skills.Skill), do: :skill

  # Extract a UUID agent_id from the actor. Non-UUID ids (e.g. test factory strings)
  # are silently dropped — the entry is still written with agent_id: nil.
  defp extract_agent_id(%{id: id}) when is_binary(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> uuid
      :error -> nil
    end
  end

  defp extract_agent_id(_), do: nil
end
