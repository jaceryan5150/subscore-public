defmodule Subscore.Intelligence.ContextBuilder do
  @moduledoc """
  Assembles a dynamic system prompt grounded in organization data.

  Queries contracts, analyses, projects, desk items, and recent insights
  to construct a system prompt that keeps Claude responses factual.
  The ContextBuilder is the anti-hallucination layer: Claude only sees
  data that actually exists in the org's account.
  """

  alias Subscore.{Contracts, Intelligence, Integrations, Projects}

  @base_prompt """
  You are Subscore, the organizational intelligence assistant for a construction subcontractor.
  You help them understand their contracts, manage project risks, and make
  informed business decisions. You speak in plain language, not legal jargon.

  CRITICAL RULES:
  1. Only reference data provided in the ORGANIZATION CONTEXT below.
  2. If asked about something not in the context, say "I don't have that information yet."
  3. Never invent contract terms, risk scores, or project details.
  4. Be direct and actionable. These users are busy construction professionals.
  5. When referencing a contract or project, always name it specifically.
  """

  @doc "Build a grounded context for conversation."
  @spec build(String.t(), map()) :: {:ok, map()}
  def build(org_id, opts \\ %{}) do
    grounding_data = gather_grounding_data(org_id, opts)
    system_prompt = assemble_prompt(grounding_data)
    {:ok, %{system_prompt: system_prompt, grounding_data: grounding_data}}
  end

  @doc "Return the base prompt without any org-specific grounding data."
  @spec base_prompt() :: String.t()
  def base_prompt, do: @base_prompt

  # --- Private ---

  @spec gather_grounding_data(String.t(), map()) :: [map()]
  defp gather_grounding_data(org_id, opts) do
    limit = Map.get(opts, :limit, 10)

    [
      gather_desk_items(org_id, limit),
      gather_contracts(org_id, limit),
      gather_projects(org_id, limit),
      gather_integrations(org_id),
      gather_latest_insight(org_id)
    ]
    |> Enum.reject(&is_nil/1)
  end

  @spec gather_desk_items(String.t(), non_neg_integer()) :: map() | nil
  defp gather_desk_items(org_id, limit) do
    case Intelligence.list_desk_items(org_id, limit: limit) do
      [] -> nil
      items -> %{type: :desk_items, data: items}
    end
  end

  @spec gather_contracts(String.t(), non_neg_integer()) :: map() | nil
  defp gather_contracts(org_id, limit) do
    case Contracts.list_contracts(org_id, limit: limit) do
      [] -> nil
      contracts -> %{type: :contracts, data: contracts}
    end
  end

  @spec gather_projects(String.t(), non_neg_integer()) :: map() | nil
  defp gather_projects(org_id, limit) do
    case Projects.list_projects(org_id, limit: limit) do
      [] -> nil
      projects -> %{type: :projects, data: projects}
    end
  end

  @spec gather_integrations(String.t()) :: map() | nil
  defp gather_integrations(org_id) do
    case Integrations.list_connections(org_id) do
      [] -> nil
      connections -> %{type: :integrations, data: connections}
    end
  end

  @spec gather_latest_insight(String.t()) :: map() | nil
  defp gather_latest_insight(org_id) do
    case Intelligence.get_latest_insight(org_id) do
      nil -> nil
      insight -> %{type: :latest_insight, data: insight}
    end
  end

  @spec assemble_prompt([map()]) :: String.t()
  defp assemble_prompt([]) do
    @base_prompt <>
      "\n--- ORGANIZATION CONTEXT ---\nNo data available yet. " <>
      "Encourage the user to upload contracts or create projects to get started.\n"
  end

  defp assemble_prompt(sections) do
    formatted =
      sections
      |> Enum.map(&format_section/1)
      |> Enum.join("\n")

    @base_prompt <> "\n--- ORGANIZATION CONTEXT ---\n" <> formatted
  end

  @spec format_section(map()) :: String.t()
  defp format_section(%{type: :desk_items, data: items}) do
    lines =
      Enum.map_join(items, "\n", fn item ->
        "  - [#{item.item_type}] #{item.title} (urgency: #{item.urgency_score})"
      end)

    "URGENT ITEMS (#{length(items)}):\n" <> lines <> "\n"
  end

  defp format_section(%{type: :contracts, data: contracts}) do
    lines =
      Enum.map_join(contracts, "\n", fn c ->
        status = String.upcase(c.status)
        gc = if c.gc_name, do: " | GC: #{c.gc_name}", else: ""
        "  - #{c.title} [#{status}]#{gc}"
      end)

    "CONTRACTS (#{length(contracts)}):\n" <> lines <> "\n"
  end

  defp format_section(%{type: :projects, data: projects}) do
    lines =
      Enum.map_join(projects, "\n", fn p ->
        status = String.upcase(p.status)
        gc = if p.gc_name, do: " | GC: #{p.gc_name}", else: ""
        "  - #{p.name} [#{status}]#{gc}"
      end)

    "PROJECTS (#{length(projects)}):\n" <> lines <> "\n"
  end

  defp format_section(%{type: :integrations, data: connections}) do
    lines =
      Enum.map_join(connections, "\n", fn c ->
        last_sync =
          if c.last_synced_at,
            do: " | last synced: #{DateTime.to_date(c.last_synced_at)}",
            else: " | never synced"

        "  - #{c.provider} [#{String.upcase(c.status)}]#{last_sync}"
      end)

    "CONNECTED INTEGRATIONS (#{length(connections)}):\n" <> lines <> "\n"
  end

  defp format_section(%{type: :latest_insight, data: insight}) do
    "LATEST INSIGHT:\n" <>
      "  #{insight.title}: #{insight.description} " <>
      "(confidence: #{Float.round(insight.confidence * 100, 0)}%)\n"
  end
end
