defmodule Subscore.Kernel.LLM.PromptRegistryTest do
  use ExUnit.Case, async: true

  alias Subscore.Kernel.LLM.PromptRegistry

  test "get/1 returns prompt for all registered names" do
    for name <- [
          :clause_classification,
          :risk_assessment,
          :negotiation,
          :summarization,
          :contract_generation,
          :document_classification
        ] do
      assert {:ok, %{system: system, user: user, version: version}} = PromptRegistry.get(name)
      assert is_binary(system) and byte_size(system) > 0
      assert is_binary(user) and byte_size(user) > 0
      assert version == "1.0.0"
    end
  end

  test "get/1 returns error for unknown prompt" do
    assert {:error, :not_found} = PromptRegistry.get(:nonexistent)
  end

  test "render/2 replaces {{variable}} placeholders" do
    template = "Classify: {{clauses}}"
    result = PromptRegistry.render(template, %{clauses: "Clause 1\nClause 2"})
    assert result == "Classify: Clause 1\nClause 2"
  end

  test "render/2 handles multiple variables" do
    template = "Type: {{clause_type}}, Score: {{risk_score}}"
    result = PromptRegistry.render(template, %{clause_type: "indemnity", risk_score: 85})
    assert result == "Type: indemnity, Score: 85"
  end

  test "render/2 leaves unmatched placeholders intact" do
    template = "{{present}} and {{missing}}"
    result = PromptRegistry.render(template, %{present: "here"})
    assert result == "here and {{missing}}"
  end

  test "list/0 returns all prompt names" do
    names = PromptRegistry.list()
    assert :clause_classification in names
    assert :risk_assessment in names
    assert :negotiation in names
    assert :summarization in names
    assert :contract_generation in names
    assert :document_classification in names
  end

  test "clause_types/0 returns all 13 types" do
    types = PromptRegistry.clause_types()
    assert length(types) == 13
    assert "indemnity" in types
    assert "payment" in types
    assert "scope_of_work" in types
    assert "other" in types
  end

  test "classification system prompt references all 13 clause types" do
    {:ok, %{system: system}} = PromptRegistry.get(:clause_classification)

    for type <- PromptRegistry.clause_types() do
      assert String.contains?(system, type),
             "Classification prompt missing clause type: #{type}"
    end
  end

  test "risk assessment system prompt defines all three risk levels" do
    {:ok, %{system: system}} = PromptRegistry.get(:risk_assessment)
    assert String.contains?(system, "HIGH RISK")
    assert String.contains?(system, "MEDIUM RISK")
    assert String.contains?(system, "LOW RISK")
  end

  test "negotiation system prompt defines two-tier edit system" do
    {:ok, %{system: system}} = PromptRegistry.get(:negotiation)
    assert String.contains?(system, "SAFE EDIT")
    assert String.contains?(system, "STRETCH EDIT")
    assert String.contains?(system, "SURGICAL EDITING")
  end

  test "contract_generation prompt references subcontractor context" do
    {:ok, prompt} = PromptRegistry.get(:contract_generation)
    assert String.contains?(prompt.system, "subcontractor")
    assert String.contains?(prompt.user, "{{template_skeleton}}")
  end

  describe "document_classification prompt" do
    test "returns document_classification prompt with all valid document types" do
      assert {:ok, prompt} = PromptRegistry.get(:document_classification)
      assert is_binary(prompt.system)
      assert is_binary(prompt.user)
      assert prompt.version == PromptRegistry.version()

      # Prompt must list all valid document types
      for type <-
            ~w(contract drawing spec estimate photo rfi submittal change_order daily_log unknown) do
        assert prompt.system =~ type,
               "Document classification prompt missing document type: #{type}"
      end
    end

    test "render replaces document_classification placeholders" do
      {:ok, prompt} = PromptRegistry.get(:document_classification)

      rendered =
        PromptRegistry.render(prompt.user, %{
          filename: "project-docs.pdf",
          text_excerpt: "This agreement is entered into..."
        })

      assert rendered =~ "project-docs.pdf"
      assert rendered =~ "This agreement is entered into..."
    end
  end
end
