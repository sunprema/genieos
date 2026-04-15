defmodule Genieos.Embeddings.OpenAIClient do
  @moduledoc """
  Embedding client that calls the OpenAI `text-embedding-3-small` model.
  Reads `OPENAI_API_KEY` from the environment.
  """

  @behaviour Genieos.Embeddings.Client

  @url "https://api.openai.com/v1/embeddings"
  @model "text-embedding-3-small"

  @impl true
  def generate(texts) when is_list(texts) do
    api_key = System.get_env("OPENAI_API_KEY")

    if is_nil(api_key) do
      {:error, "OPENAI_API_KEY environment variable is not set"}
    else
      case Req.post(@url,
             json: %{input: texts, model: @model},
             headers: [{"Authorization", "Bearer #{api_key}"}]
           ) do
        {:ok, %{status: 200, body: %{"data" => data}}} ->
          vectors =
            data
            |> Enum.sort_by(& &1["index"])
            |> Enum.map(& &1["embedding"])

          {:ok, vectors}

        {:ok, %{status: status, body: body}} ->
          {:error, "OpenAI API error #{status}: #{inspect(body)}"}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end
end
