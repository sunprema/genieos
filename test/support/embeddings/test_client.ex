defmodule Genieos.Embeddings.TestClient do
  @moduledoc """
  Embedding client for tests. Behaviour is controlled per-process via the
  process dictionary:

    - Not set / nil: returns a zero vector of the correct dimension (1536)
    - `{:ok, fn text -> [float()] end}`: calls the function to produce a vector
    - `{:error, reason}`: returns `{:error, reason}`
  """

  @behaviour Genieos.Embeddings.Client
  @dimensions 1536

  @impl true
  def generate(texts) do
    case Process.get(:mock_embeddings) do
      {:error, reason} ->
        {:error, reason}

      {:ok, generate_fn} when is_function(generate_fn, 1) ->
        {:ok, Enum.map(texts, generate_fn)}

      _ ->
        {:ok, Enum.map(texts, fn _ -> List.duplicate(0.0, @dimensions) end)}
    end
  end

  @doc "Helper: configure the mock to call `fun` for each text."
  def setup(fun) when is_function(fun, 1) do
    Process.put(:mock_embeddings, {:ok, fun})
  end

  @doc "Helper: configure the mock to fail with `reason`."
  def setup_error(reason) do
    Process.put(:mock_embeddings, {:error, reason})
  end

  @doc "Helper: reset the mock to the default zero-vector behaviour."
  def reset do
    Process.delete(:mock_embeddings)
  end
end
