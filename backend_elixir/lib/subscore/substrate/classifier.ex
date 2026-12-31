defmodule Subscore.Substrate.Classifier do
  @moduledoc """
  Document classifier with two strategies: fast filename-based rules and
  LLM-based content classification.

  `classify_by_filename/1` matches filename patterns as a fast first pass.
  `classify_by_content/3` sends a text excerpt to the LLM Gateway for
  higher-accuracy classification of ambiguous documents.

  Both return `{:ok, type, confidence}` and never crash.
  """

  require Logger

  alias Subscore.Kernel.LLM.Gateway
  alias Subscore.Kernel.LLM.PromptRegistry

  @valid_types ~w(contract drawing spec estimate photo rfi submittal change_order daily_log unknown)

  @type_normalization %{
    "specification" => "spec",
    "specifications" => "spec",
    "change order" => "change_order",
    "changeorder" => "change_order",
    "daily log" => "daily_log",
    "dailylog" => "daily_log",
    "request for information" => "rfi"
  }

  @contract_patterns [
    ~r/contract/i,
    ~r/subcontract/i,
    ~r/agreement/i,
    ~r/master\s*service/i
  ]

  @drawing_patterns [
    ~r/^[A-Z]{1,3}[-.]?\d{1,4}/,
    ~r/floor\s*plan/i,
    ~r/elevation/i,
    ~r/detail/i,
    ~r/section\s*\d/i,
    ~r/drawing/i
  ]

  @spec_patterns [
    ~r/section\s*\d{2}/i,
    ~r/division\s*\d{1,2}/i,
    ~r/specification/i
  ]

  @estimate_patterns [
    ~r/estimate/i,
    ~r/bid[\s_]?proposal/i,
    ~r/cost[\s_]?(breakdown|summary)/i,
    ~r/takeoff/i,
    ~r/quote/i
  ]

  @change_order_patterns [
    ~r/change\s*order/i,
    ~r/CO[-\s]?\d+/i,
    ~r/modification/i
  ]

  @rfi_patterns [
    ~r/RFI[\s-]?\d+/i,
    ~r/request\s*for\s*information/i
  ]

  @submittal_patterns [
    ~r/submittal/i,
    ~r/shop\s*drawing/i
  ]

  @image_extensions ~w(.jpg .jpeg .png .heic .heif .webp)

  @doc "Classify a document by its filename. Returns {:ok, type, confidence}."
  @spec classify_by_filename(String.t()) :: {:ok, String.t(), float()}
  def classify_by_filename(filename) when is_binary(filename) do
    basename = Path.basename(filename)
    ext = Path.extname(filename) |> String.downcase()

    cond do
      ext in @image_extensions -> {:ok, "photo", 0.9}
      matches_any?(basename, @change_order_patterns) -> {:ok, "change_order", 0.8}
      matches_any?(basename, @rfi_patterns) -> {:ok, "rfi", 0.8}
      matches_any?(basename, @contract_patterns) -> {:ok, "contract", 0.8}
      matches_any?(basename, @submittal_patterns) -> {:ok, "submittal", 0.7}
      matches_any?(basename, @spec_patterns) -> {:ok, "spec", 0.7}
      matches_any?(basename, @drawing_patterns) -> {:ok, "drawing", 0.7}
      matches_any?(basename, @estimate_patterns) -> {:ok, "estimate", 0.7}
      true -> {:ok, "unknown", 0.0}
    end
  end

  @doc """
  Classify a document by its content using LLM analysis.

  Sends the first 2000 chars of text + filename to Claude for classification.
  Returns `{:ok, type, confidence}` — never crashes. Falls back to
  `{"unknown", 0.0}` on any error.
  """
  @spec classify_by_content(String.t(), String.t(), String.t()) :: {:ok, String.t(), float()}
  def classify_by_content(text, filename, organization_id) do
    excerpt = String.slice(text, 0..1999)
    {:ok, prompt} = PromptRegistry.get(:document_classification)

    rendered_user =
      PromptRegistry.render(prompt.user, %{
        filename: filename,
        text_excerpt: excerpt
      })

    task_context = %{type: :classification, complexity: :medium, organization_id: organization_id}

    case Gateway.complete(task_context, %{
           system_prompt: prompt.system,
           user_prompt: rendered_user
         }) do
      {:ok, %{content: content}} ->
        parse_classification_response(content)

      {:error, reason} ->
        Logger.warning("Classifier: LLM classification failed — #{inspect(reason)}")
        {:ok, "unknown", 0.0}
    end
  end

  @spec parse_classification_response(String.t()) :: {:ok, String.t(), float()}
  defp parse_classification_response(content) do
    cleaned = strip_markdown_fences(content)

    case Jason.decode(cleaned) do
      {:ok, %{"document_type" => raw_type, "confidence" => confidence}} ->
        type = normalize_type(raw_type)

        if type in @valid_types do
          {:ok, type, confidence / 1}
        else
          Logger.warning(
            "Classifier: LLM returned invalid type '#{raw_type}' — falling back to unknown"
          )

          {:ok, "unknown", 0.0}
        end

      _ ->
        Logger.warning(
          "Classifier: failed to parse LLM response — #{String.slice(content, 0..100)}"
        )

        {:ok, "unknown", 0.0}
    end
  end

  @spec normalize_type(String.t()) :: String.t()
  defp normalize_type(raw) do
    downcased = raw |> String.downcase() |> String.trim()
    Map.get(@type_normalization, downcased, downcased)
  end

  # Strip markdown code fences (```json ... ```) that LLMs sometimes wrap around JSON
  @spec strip_markdown_fences(String.t()) :: String.t()
  defp strip_markdown_fences(text) do
    text
    |> String.trim()
    |> then(fn t ->
      case Regex.run(~r/```(?:json)?\s*\n?([\s\S]*?)\n?\s*```/, t) do
        [_full, inner] -> String.trim(inner)
        _ -> t
      end
    end)
  end

  @spec matches_any?(String.t(), [Regex.t()]) :: boolean()
  defp matches_any?(text, patterns) do
    Enum.any?(patterns, &Regex.match?(&1, text))
  end
end
