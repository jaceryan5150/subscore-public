defmodule Subscore.Parsing.PdfRenderer do
  @moduledoc """
  Renders individual PDF pages to PNG images using pdftoppm (poppler-utils).
  Used for vision-based text extraction of scanned construction documents.
  """

  require Logger

  @default_dpi 200
  @default_max_dimension 2048

  @doc """
  Render a single page of a PDF to a PNG binary.

  Returns the raw PNG binary data for direct base64 encoding.
  Downscales if the rendered image exceeds max_dimension pixels on its longest side.

  ## Options
    * `:dpi` - Render DPI (default: #{@default_dpi})
    * `:max_dimension` - Maximum pixel dimension on longest side (default: #{@default_max_dimension})
  """
  @spec render_page(String.t(), pos_integer(), keyword()) :: {:ok, binary()} | {:error, term()}
  def render_page(pdf_path, page_number, opts \\ []) do
    dpi = Keyword.get(opts, :dpi, @default_dpi)
    max_dim = Keyword.get(opts, :max_dimension, @default_max_dimension)

    with :ok <- validate_pdftoppm(),
         :ok <- validate_file(pdf_path),
         {:ok, png_path} <- do_render(pdf_path, page_number, dpi, max_dim) do
      try do
        case File.read(png_path) do
          {:ok, binary} -> {:ok, binary}
          {:error, reason} -> {:error, {:read_failed, reason}}
        end
      after
        File.rm(png_path)
      end
    end
  end

  @spec validate_pdftoppm() :: :ok | {:error, :pdftoppm_not_available}
  defp validate_pdftoppm do
    case System.find_executable("pdftoppm") do
      nil -> {:error, :pdftoppm_not_available}
      _path -> :ok
    end
  end

  @spec validate_file(String.t()) :: :ok | {:error, :file_not_found}
  defp validate_file(path) do
    if File.exists?(path), do: :ok, else: {:error, :file_not_found}
  end

  @spec do_render(String.t(), pos_integer(), pos_integer(), pos_integer()) ::
          {:ok, String.t()} | {:error, term()}
  defp do_render(pdf_path, page_number, dpi, max_dim) do
    output_prefix =
      Path.join(
        System.tmp_dir!(),
        "subscore_render_#{:erlang.unique_integer([:positive])}"
      )

    args = [
      "-png",
      "-r",
      to_string(dpi),
      "-scale-to",
      to_string(max_dim),
      "-f",
      to_string(page_number),
      "-l",
      to_string(page_number),
      "-singlefile",
      pdf_path,
      output_prefix
    ]

    case System.cmd("pdftoppm", args, stderr_to_stdout: true) do
      {_output, 0} ->
        png_path = output_prefix <> ".png"

        if File.exists?(png_path) do
          {:ok, png_path}
        else
          {:error, :render_produced_no_output}
        end

      {output, exit_code} ->
        Logger.warning("pdftoppm failed (exit #{exit_code}): #{String.slice(output, 0..200)}")
        {:error, {:pdftoppm_failed, exit_code}}
    end
  end
end
