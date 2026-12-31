defmodule Subscore.Intelligence.ContextBuilderTest do
  use Subscore.DataCase, async: true

  alias Subscore.Intelligence.ContextBuilder

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Context Test Org"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "ctx-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  describe "build/2" do
    test "builds system prompt with org context", %{org: org} do
      {:ok, result} = ContextBuilder.build(org.id)

      assert is_binary(result.system_prompt)
      assert result.system_prompt =~ "Subscore"
      assert result.system_prompt =~ "subcontractor"
      assert is_list(result.grounding_data)
    end

    test "includes contract summaries when available", %{org: org, user: user} do
      {:ok, _contract} =
        Subscore.Contracts.create_contract(%{
          organization_id: org.id,
          uploaded_by_user_id: user.id,
          title: "Henderson GC - Riverside",
          gc_name: "Henderson General",
          source_file_url: "/uploads/henderson.pdf",
          file_type: "application/pdf",
          file_size_bytes: 102_400
        })

      {:ok, result} = ContextBuilder.build(org.id)

      contracts_section =
        Enum.find(result.grounding_data, fn section -> section.type == :contracts end)

      assert contracts_section != nil
      assert length(contracts_section.data) == 1
      assert hd(contracts_section.data).title == "Henderson GC - Riverside"
      assert result.system_prompt =~ "Henderson GC - Riverside"
      assert result.system_prompt =~ "CONTRACTS"
    end

    test "includes desk items for urgent context", %{org: org} do
      {:ok, _item} =
        Subscore.Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "High-risk indemnity clause",
          urgency_score: 92.0,
          item_type: "risk_alert",
          source_type: "clause",
          source_id: "cl-abc"
        })

      {:ok, result} = ContextBuilder.build(org.id)

      desk_section =
        Enum.find(result.grounding_data, fn section -> section.type == :desk_items end)

      assert desk_section != nil
      assert length(desk_section.data) == 1
      assert result.system_prompt =~ "High-risk indemnity clause"
      assert result.system_prompt =~ "URGENT ITEMS"
    end

    test "includes projects when available", %{org: org} do
      {:ok, _project} =
        Subscore.Projects.create_project(%{
          organization_id: org.id,
          name: "Riverside Office Tower",
          gc_name: "Henderson General",
          status: "active"
        })

      {:ok, result} = ContextBuilder.build(org.id)

      projects_section =
        Enum.find(result.grounding_data, fn section -> section.type == :projects end)

      assert projects_section != nil
      assert hd(projects_section.data).name == "Riverside Office Tower"
      assert result.system_prompt =~ "Riverside Office Tower"
      assert result.system_prompt =~ "PROJECTS"
    end

    test "includes latest insight when available", %{org: org} do
      {:ok, _insight} =
        Subscore.Intelligence.create_insight(%{
          organization_id: org.id,
          insight_type: "pattern_detected",
          title: "Henderson uses broad indemnity",
          description: "80% of Henderson contracts include broad-form indemnity clauses",
          confidence: 0.85
        })

      {:ok, result} = ContextBuilder.build(org.id)

      insight_section =
        Enum.find(result.grounding_data, fn section -> section.type == :latest_insight end)

      assert insight_section != nil
      assert result.system_prompt =~ "Henderson uses broad indemnity"
      assert result.system_prompt =~ "LATEST INSIGHT"
    end

    test "works for org with no data", %{org: org} do
      {:ok, result} = ContextBuilder.build(org.id)

      assert result.system_prompt =~ "Subscore"
      assert result.system_prompt =~ "subcontractor"
      assert result.system_prompt =~ "No data available yet"
      assert result.grounding_data == []
    end

    test "respects limit option", %{org: org, user: user} do
      for i <- 1..5 do
        Subscore.Contracts.create_contract(%{
          organization_id: org.id,
          uploaded_by_user_id: user.id,
          title: "Contract #{i}",
          source_file_url: "/uploads/c#{i}.pdf",
          file_type: "application/pdf",
          file_size_bytes: 1024
        })
      end

      {:ok, result} = ContextBuilder.build(org.id, %{limit: 2})

      contracts_section =
        Enum.find(result.grounding_data, fn section -> section.type == :contracts end)

      assert length(contracts_section.data) == 2
    end
  end

  describe "base_prompt/0" do
    test "returns the base prompt string" do
      prompt = ContextBuilder.base_prompt()

      assert is_binary(prompt)
      assert prompt =~ "Subscore"
      assert prompt =~ "CRITICAL RULES"
      assert prompt =~ "subcontractor"
    end
  end
end
