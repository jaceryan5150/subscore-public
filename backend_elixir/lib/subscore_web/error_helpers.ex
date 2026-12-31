defmodule SubscoreWeb.ErrorHelpers do
  @moduledoc """
  Shared error formatting utilities for API controllers.

  Translates Ecto changeset errors into human-readable maps
  suitable for JSON API responses.
  """

  @doc """
  Traverse an Ecto changeset and format validation errors into a map.

  Interpolates error message parameters (e.g., `%{count}`) into
  the message string, producing clean, client-friendly error messages.

  ## Examples

      iex> format_errors(changeset)
      %{name: ["can't be blank"], amount: ["must be greater than 0"]}
  """
  @spec format_errors(Ecto.Changeset.t()) :: %{atom() => [String.t()]}
  def format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
