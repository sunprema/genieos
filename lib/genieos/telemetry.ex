defmodule Genieos.Telemetry do
  @moduledoc """
  Attaches structured-JSON telemetry handlers for MCP requests, graph traversals,
  and embedding calls. Output is compatible with Datadog / Grafana / Vector.

  Call `attach/0` once during application startup.
  """

  require Logger

  @events [
    [:genieos, :mcp, :request, :stop],
    [:genieos, :graph, :traversal, :stop],
    [:genieos, :embeddings, :request, :stop]
  ]

  def attach do
    for event <- @events do
      handler_id = "genieos-telemetry-#{Enum.join(event, "-")}"

      :telemetry.attach(
        handler_id,
        event,
        &__MODULE__.handle_event/4,
        nil
      )
    end

    :ok
  end

  def handle_event(event, measurements, metadata, _config) do
    log =
      measurements
      |> Map.merge(metadata)
      |> Map.put(:event, Enum.join(event, "."))
      |> Map.put(:timestamp, DateTime.to_iso8601(DateTime.utc_now()))

    Logger.info(Jason.encode!(log))
  rescue
    e ->
      Logger.warning(
        "[Telemetry] Failed to encode event #{inspect(event)}: #{Exception.message(e)}"
      )
  end
end
