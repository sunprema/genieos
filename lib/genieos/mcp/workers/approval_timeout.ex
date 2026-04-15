defmodule Genieos.MCP.Workers.ApprovalTimeout do
  @moduledoc """
  Oban worker that expires a pending approval request after `timeout_minutes`.

  Scheduled by `ExecuteSkill` when it creates an approval request.
  If the request has already been resolved (approved/rejected), this is a no-op.
  """

  use Oban.Worker, queue: :default, max_attempts: 3

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"request_id" => request_id}}) do
    case Genieos.MCP.get_approval_request(request_id, authorize?: false) do
      {:ok, %{status: :pending} = request} ->
        case Genieos.MCP.expire_request(request, authorize?: false) do
          {:ok, _} ->
            Logger.info("[ApprovalTimeout] expired request=#{request_id}")
            :ok

          {:error, reason} ->
            Logger.error(
              "[ApprovalTimeout] failed to expire request=#{request_id}: #{inspect(reason)}"
            )

            {:error, reason}
        end

      {:ok, _request} ->
        # Already resolved — no-op
        :ok

      {:error, _} ->
        Logger.warning("[ApprovalTimeout] request not found: #{request_id}")
        :ok
    end
  end

  @doc """
  Schedules an expiry job for the given request ID after `timeout_minutes`.
  """
  def schedule(request_id, timeout_minutes) do
    %{request_id: request_id}
    |> new(schedule_in: timeout_minutes * 60)
    |> Oban.insert()
  end
end
