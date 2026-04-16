defmodule Genieos.Audit do
  use Ash.Domain, otp_app: :genieos

  resources do
    resource Genieos.Audit.Entry do
      define :create_entry, action: :create
      define :list_entries, action: :read
    end
  end

  @doc """
  Creates an audit log entry. Must be called inside `Task.start/1` per rule 4.5 —
  a failure here must never crash the calling process.
  """
  def log(attrs) do
    create_entry(attrs, authorize?: false)
  end

  @doc """
  Returns the N most recent audit entries, optionally offset for pagination.
  """
  def list_recent(limit \\ 10, offset \\ 0) do
    require Ash.Query

    Genieos.Audit.Entry
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(limit)
    |> Ash.Query.offset(offset)
    |> Ash.read!(authorize?: false)
  end

  @doc """
  Returns all audit entries for a given agent_id. Bypasses authorization so it
  can be called from background tasks and test factories.
  """
  def list_for_agent!(agent_id, opts \\ []) do
    require Ash.Query

    Genieos.Audit.Entry
    |> Ash.Query.filter(agent_id == ^agent_id)
    |> Ash.read!(opts)
  end

  @doc """
  Returns the N most recent audit entries for a given skill (target_id).
  """
  def list_for_skill!(skill_id, limit \\ 20) do
    require Ash.Query

    Genieos.Audit.Entry
    |> Ash.Query.filter(target_id == ^skill_id and target_type == :skill)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(limit)
    |> Ash.read!(authorize?: false)
  end
end
