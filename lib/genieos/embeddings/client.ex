defmodule Genieos.Embeddings.Client do
  @moduledoc """
  Behaviour for embedding generation. The active implementation is selected by the
  `:embedding_provider` application config key (set via the `EMBEDDING_PROVIDER`
  env var in runtime.exs). Defaults to `Genieos.Embeddings.OpenAIClient`.
  """

  @callback generate(texts :: [String.t()]) ::
              {:ok, [[float()]]} | {:error, term()}

  @doc "Returns the configured embedding client module."
  def client do
    Application.get_env(:genieos, :embedding_provider, Genieos.Embeddings.OpenAIClient)
  end

  @doc "Generates embeddings for the given list of texts using the configured client."
  def generate(texts) do
    provider = client()
    start = System.monotonic_time(:millisecond)
    result = provider.generate(texts)
    latency_ms = System.monotonic_time(:millisecond) - start

    :telemetry.execute(
      [:genieos, :embeddings, :request, :stop],
      %{latency_ms: latency_ms},
      %{provider: provider, success: match?({:ok, _}, result)}
    )

    result
  end
end
