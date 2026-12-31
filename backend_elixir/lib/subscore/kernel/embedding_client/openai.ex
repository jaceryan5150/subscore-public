defmodule Subscore.Kernel.EmbeddingClient.OpenAI do
  @moduledoc """
  OpenAI text-embedding-3-small provider.

  Uses Req for HTTP, consistent with the rest of the project.
  Supports Matryoshka dimensions — defaults to 1536 but can be reduced
  to 256 for storage efficiency at some recall cost.
  """
  @behaviour Subscore.Kernel.EmbeddingClient

  @api_url "https://api.openai.com/v1/embeddings"
  @default_model "text-embedding-3-small"
  @default_dimensions 1536

  require Logger

  @impl true
  @spec generate(String.t(), keyword()) :: {:ok, [float()]} | {:error, term()}
  def generate(text, opts) do
    model = Keyword.get(opts, :model, @default_model)
    dimensions = Keyword.get(opts, :dimensions, @default_dimensions)
    body = %{input: text, model: model, dimensions: dimensions}

    case post_embedding(body) do
      {:ok, %{"data" => [%{"embedding" => vector}]}} ->
        {:ok, vector}

      {:ok, unexpected} ->
        Logger.error("EmbeddingClient unexpected response: #{inspect(unexpected)}")
        {:error, :unexpected_response}

      {:error, reason} ->
        Logger.error("EmbeddingClient error: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @impl true
  @spec generate_batch([String.t()], keyword()) :: {:ok, [[float()]]} | {:error, term()}
  def generate_batch(texts, opts) when is_list(texts) do
    model = Keyword.get(opts, :model, @default_model)
    dimensions = Keyword.get(opts, :dimensions, @default_dimensions)
    body = %{input: texts, model: model, dimensions: dimensions}

    case post_embedding(body) do
      {:ok, %{"data" => data}} ->
        vectors = data |> Enum.sort_by(& &1["index"]) |> Enum.map(& &1["embedding"])
        {:ok, vectors}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp post_embedding(body) do
    api_key = Application.get_env(:subscore, :openai_api_key)

    if api_key do
      case Req.post(@api_url,
             json: body,
             headers: [{"authorization", "Bearer #{api_key}"}],
             receive_timeout: 30_000
           ) do
        {:ok, %{status: 200, body: response_body}} ->
          {:ok, response_body}

        {:ok, %{status: status, body: response_body}} ->
          {:error, {:api_error, status, response_body}}

        {:error, reason} ->
          {:error, {:http_error, reason}}
      end
    else
      {:error, :openai_api_key_not_configured}
    end
  end
end
