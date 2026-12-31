defmodule Subscore.Parsing.PdfParser do
  @moduledoc """
  PDF text extraction using `pdftotext` system command.
  """

  @doc """
  Extract text from a PDF file path.
  Returns `{:ok, text}` or `{:error, reason}`.
  """
  def extract_text(pdf_path) do
    if File.exists?(pdf_path) do
      extract_with_pdftotext(pdf_path)
    else
      {:error, :file_not_found}
    end
  end

  @doc "Get total page count of a PDF."
  @spec page_count(String.t()) :: {:ok, pos_integer()} | {:error, term()}
  def page_count(pdf_path) do
    if File.exists?(pdf_path) do
      case System.cmd("pdfinfo", [pdf_path], stderr_to_stdout: true) do
        {output, 0} ->
          case Regex.run(~r/Pages:\s+(\d+)/, output) do
            [_, count] -> {:ok, String.to_integer(count)}
            _ -> {:error, :page_count_not_found}
          end

        {error, _} ->
          {:error, {:pdfinfo_failed, error}}
      end
    else
      {:error, :file_not_found}
    end
  rescue
    e in ErlangError -> {:error, {:pdfinfo_not_available, Exception.message(e)}}
  end

  @doc "Extract text from a single page of a PDF."
  @spec extract_page(String.t(), pos_integer()) :: {:ok, String.t()} | {:error, term()}
  def extract_page(pdf_path, page_number) when is_integer(page_number) and page_number >= 1 do
    if File.exists?(pdf_path) do
      with {:ok, total} <- page_count(pdf_path) do
        if page_number > total do
          {:error, :page_out_of_range}
        else
          page_str = Integer.to_string(page_number)

          case System.cmd(
                 "pdftotext",
                 ["-f", page_str, "-l", page_str, "-layout", pdf_path, "-"],
                 stderr_to_stdout: true
               ) do
            {text, 0} -> {:ok, String.trim(text)}
            {error, _} -> {:error, {:pdftotext_failed, error}}
          end
        end
      end
    else
      {:error, :file_not_found}
    end
  rescue
    e in ErlangError -> {:error, {:pdftotext_not_available, Exception.message(e)}}
  end

  defp extract_with_pdftotext(path) do
    case System.cmd("pdftotext", ["-layout", path, "-"], stderr_to_stdout: true) do
      {text, 0} when byte_size(text) > 0 ->
        {:ok, String.trim(text)}

      {"", 0} ->
        {:error, :empty_pdf}

      {error_output, _code} ->
        {:error, {:pdftotext_failed, error_output}}
    end
  rescue
    e in ErlangError ->
      {:error, {:pdftotext_not_available, Exception.message(e)}}
  end
end
