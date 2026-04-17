defmodule GenieosWeb.HealthController do
  @moduledoc """
  `GET /health` and `GET /ready` probes for load balancers and Kubernetes.
  """

  use GenieosWeb, :controller

  def health(conn, _params) do
    oban_queue_depth =
      try do
        Oban.check_queue(queue: :default)[:local_limit] || 0
      rescue
        _ -> 0
      end

    embedding_provider =
      case Application.get_env(:genieos, :embedding_provider, Genieos.Embeddings.OpenAIClient) do
        Genieos.Embeddings.OllamaClient -> "ollama"
        _ -> "openai"
      end

    json(conn, %{
      status: "ok",
      graph_nodes: Genieos.Graph.node_count(),
      graph_edges: Genieos.Graph.edge_count(),
      oban_queue_depth: oban_queue_depth,
      embedding_provider: embedding_provider
    })
  end

  def ready(conn, _params) do
    ready? = :persistent_term.get({:genieos, :graph_ready}, false)

    if ready? do
      json(conn, %{status: "ready"})
    else
      conn
      |> put_status(503)
      |> json(%{status: "not_ready", reason: "graph loading in progress"})
    end
  end
end
