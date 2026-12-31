defmodule Subscore.Substrate.Pipeline.Extractor do
  @moduledoc """
  Phase 1: Extract text from uploaded document.
  Uses PdfParser for text-based PDFs, with Claude Vision fallback
  for scanned documents (<50 chars per page).
  """

  alias Subscore.Kernel.LLM.Gateway
  alias Subscore.Parsing.PdfParser
  alias Subscore.Parsing.PdfRenderer
  alias Subscore.Storage

  require Logger

  @min_chars_per_page 50
  @max_vision_pages 10

  @vision_system_prompt """
  Extract ALL text visible on this construction document page. Include headers,
  footers, title blocks, notes, callouts, dimensions, and any other text.
  Preserve the reading order. Return only the extracted text, no commentary.
  """

  @image_types ~w(image/jpeg image/png image/heic image/heif image/webp)

  @doc "Extract text from the document. Populates state.extraction."
  @spec run(map()) :: {:ok, map()} | {:error, term(), map()}
  def run(state) do
    doc_record = state._document_record

    if doc_record.file_type in @image_types do
      do_extract_image(state)
    else
      with {:ok, file_path, temp?} <- resolve_file_path(state) do
        result = do_extract(file_path, state)
        if temp?, do: File.rm(file_path)
        result
      else
        {:error, reason} ->
          {:error, reason, update_in(state, [:system, :errors], &[{:extractor, reason} | &1])}
      end
    end
  end

  # For images (photos), use Vision API to extract any visible text
  defp do_extract_image(state) do
    org_id = get_in(state, [:context, :organization_id]) || "unknown"

    with {:ok, file_path, temp?} <- resolve_file_path(state),
         {:ok, binary} <- File.read(file_path) do
      if temp?, do: File.rm(file_path)

      image_base64 = Base.encode64(binary)
      media_type = state._document_record.file_type

      task_context = %{type: :vision, organization_id: org_id}
      prompt_opts = %{
        system_prompt: @vision_system_prompt,
        user_prompt: "Extract all text visible in this construction site photo. Include any signage, labels, or markings.",
        image_base64: image_base64,
        image_media_type: media_type
      }

      text =
        case Gateway.complete_vision(task_context, prompt_opts) do
          {:ok, %{content: content}} ->
            Logger.info("Extractor: vision extracted #{String.length(content)} chars from image")
            String.trim(content)

          {:error, reason} ->
            Logger.warning("Extractor: vision extraction failed for image — #{inspect(reason)}")
            ""
        end

      extraction = %{
        raw_text: text,
        page_count: 1,
        pages: [%{number: 1, text: text}]
      }

      {:ok, put_in(state, [:extraction], extraction)}
    else
      {:error, reason} ->
        {:error, reason, update_in(state, [:system, :errors], &[{:extractor, reason} | &1])}
    end
  end

  defp do_extract(file_path, state) do
    with {:ok, page_count} <- PdfParser.page_count(file_path),
         {:ok, pages} <- extract_all_pages(file_path, page_count) do
      # Vision fallback for sparse pages
      pages = enhance_sparse_pages(pages, file_path, state)

      raw_text = pages |> Enum.map(& &1.text) |> Enum.join("\n\n")

      extraction = %{
        raw_text: raw_text,
        page_count: page_count,
        pages: pages
      }

      {:ok, put_in(state, [:extraction], extraction)}
    else
      {:error, reason} ->
        {:error, reason, update_in(state, [:system, :errors], &[{:extractor, reason} | &1])}
    end
  end

  defp extract_all_pages(file_path, page_count) when page_count > 0 do
    1..page_count
    |> Task.async_stream(
      fn page_num ->
        case PdfParser.extract_page(file_path, page_num) do
          {:ok, text} -> {:ok, %{number: page_num, text: text}}
          {:error, :page_out_of_range} -> {:ok, %{number: page_num, text: ""}}
          {:error, reason} -> {:error, reason}
        end
      end,
      max_concurrency: 4,
      timeout: 30_000,
      on_timeout: :kill_task
    )
    |> Enum.reduce_while({:ok, []}, fn
      {:ok, {:ok, page}}, {:ok, acc} -> {:cont, {:ok, [page | acc]}}
      {:ok, {:error, reason}}, _acc -> {:halt, {:error, reason}}
      {:exit, reason}, _acc -> {:halt, {:error, {:timeout, reason}}}
    end)
    |> case do
      {:ok, pages} ->
        sorted = Enum.sort_by(pages, & &1.number)
        {:ok, sorted}

      {:error, _} = err ->
        err
    end
  end

  defp extract_all_pages(_file_path, 0), do: {:ok, []}

  # Processes up to @max_vision_pages sparse pages via Vision API.
  # Pages beyond the limit are skipped with a warning log.
  # On any failure (pdftoppm missing, Vision error, empty response),
  # keeps the original sparse text — never crashes the pipeline.
  @spec enhance_sparse_pages([map()], String.t(), map()) :: [map()]
  defp enhance_sparse_pages(pages, file_path, state) do
    sparse_pages =
      pages
      |> Enum.filter(&(String.length(&1.text) < @min_chars_per_page))
      |> Enum.take(@max_vision_pages)

    if sparse_pages == [] do
      pages
    else
      total_sparse = length(Enum.filter(pages, &(String.length(&1.text) < @min_chars_per_page)))
      remaining = total_sparse - length(sparse_pages)

      if remaining > 0 do
        Logger.warning(
          "Extractor: #{remaining} additional sparse pages beyond limit of #{@max_vision_pages} — skipping vision"
        )
      end

      Logger.info(
        "Extractor: attempting vision extraction for #{length(sparse_pages)} sparse pages"
      )

      enhanced_map =
        sparse_pages
        |> Enum.reduce(%{}, fn page, acc ->
          case extract_via_vision(file_path, page.number, state) do
            {:ok, text} when text != "" ->
              Map.put(acc, page.number, text)

            _ ->
              acc
          end
        end)

      # Replace sparse pages with vision-enhanced text
      Enum.map(pages, fn page ->
        case Map.get(enhanced_map, page.number) do
          nil -> page
          vision_text -> %{page | text: vision_text}
        end
      end)
    end
  end

  @spec extract_via_vision(String.t(), pos_integer(), map()) ::
          {:ok, String.t()} | {:error, term()}
  defp extract_via_vision(file_path, page_number, state) do
    org_id = get_in(state, [:context, :organization_id]) || "unknown"

    with {:ok, png_binary} <- PdfRenderer.render_page(file_path, page_number),
         image_base64 = Base.encode64(png_binary),
         task_context = %{type: :vision, organization_id: org_id},
         prompt_opts = %{
           system_prompt: @vision_system_prompt,
           user_prompt: "Extract all text from this construction document page.",
           image_base64: image_base64,
           image_media_type: "image/png"
         },
         {:ok, %{content: content}} <- Gateway.complete_vision(task_context, prompt_opts) do
      trimmed = String.trim(content)

      if trimmed == "" do
        Logger.warning("Extractor: vision returned empty text for page #{page_number}")
        {:error, :empty_vision_response}
      else
        Logger.info(
          "Extractor: vision extracted #{String.length(trimmed)} chars for page #{page_number}"
        )

        {:ok, trimmed}
      end
    else
      {:error, :pdftoppm_not_available} ->
        Logger.warning("Extractor: pdftoppm not available — skipping vision fallback")
        {:error, :pdftoppm_not_available}

      {:error, reason} ->
        Logger.warning(
          "Extractor: vision extraction failed for page #{page_number} — #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  # Test bypass — direct file path
  defp resolve_file_path(%{_test_file_path: path}) when is_binary(path),
    do: {:ok, path, false}

  # Production path — download from storage to temp file
  defp resolve_file_path(%{document: %{source_file_url: key}}) when is_binary(key) do
    case Storage.download_to_temp(key) do
      {:ok, tmp_path} -> {:ok, tmp_path, true}
      {:error, _} = err -> err
    end
  end

  defp resolve_file_path(_), do: {:error, :no_file_path}
end
