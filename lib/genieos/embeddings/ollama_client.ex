defmodule Genieos.Embeddings.OllamaClient do
  @moduledoc """
  Embedding client that calls a local Ollama server.
  Reads `OLLAMA_BASE_URL` (default: http://localhost:11434) and
  `OLLAMA_MODEL` (default: nomic-embed-text) from the environment.

  Note: nomic-embed-text produces 768-dimensional vectors. If using this client,
  the `embedding` column dimension must be adjusted accordingly.
  """

  @behaviour Genieos.Embeddings.Client

  @default_base_url "http://localhost:11434"
  @default_model "nomic-embed-text"

  @impl true
  def generate(texts) when is_list(texts) do
    base_url = System.get_env("OLLAMA_BASE_URL", @default_base_url)
    model = System.get_env("OLLAMA_MODEL", @default_model)
    url = "#{base_url}/api/embeddings"

    results =
      Enum.map(texts, fn text ->
        case Req.post(url, json: %{model: model, prompt: text}) do
          {:ok, %{status: 200, body: %{"embedding" => embedding}}} ->
            {:ok, embedding}

          {:ok, %{status: status, body: body}} ->
            {:error, "Ollama error #{status}: #{inspect(body)}"}

          {:error, reason} ->
            {:error, reason}
        end
      end)

    case Enum.find(results, &match?({:error, _}, &1)) do
      nil -> {:ok, Enum.map(results, fn {:ok, v} -> v end)}
      {:error, reason} -> {:error, reason}
    end
  end
end
