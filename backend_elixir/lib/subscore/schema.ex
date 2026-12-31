defmodule Subscore.Schema do
  @moduledoc """
  Shared schema configuration for all Subscore Ecto schemas.

  Prisma stores UUIDs as text and timestamps as naive_datetime (no timezone).
  This module provides consistent configuration across all schemas.
  """

  defmacro __using__(_opts) do
    quote do
      use Ecto.Schema
      import Ecto.Changeset

      # Prisma stores UUIDs as text, not native uuid
      @primary_key {:id, :string, autogenerate: false}
      @foreign_key_type :string

      @before_compile Subscore.Schema
    end
  end

  defmacro __before_compile__(_env) do
    quote do
      def generate_id do
        Ecto.UUID.generate()
      end
    end
  end

  @doc "Generate a UUID string for use as a primary key"
  def generate_id, do: Ecto.UUID.generate()

  @doc "Put a generated ID on a changeset if one isn't already set"
  def maybe_put_id(changeset) do
    if Ecto.Changeset.get_field(changeset, :id) do
      changeset
    else
      Ecto.Changeset.put_change(changeset, :id, generate_id())
    end
  end
end
