defmodule Subscore.Substrate.Pipeline.EntityTaggerTest do
  use ExUnit.Case, async: true

  alias Subscore.Substrate.Pipeline.EntityTagger

  setup do
    on_exit(fn -> Subscore.Kernel.LLM.Providers.Mock.clear_response() end)
    :ok
  end

  describe "run/1" do
    test "skips entity tagging for drawings" do
      state = %{
        document: %{document_type: "drawing"},
        extraction: %{raw_text: "A-110 FLOOR PLAN"},
        entities: [],
        system: %{errors: []}
      }

      assert {:ok, updated} = EntityTagger.run(state)
      assert updated.entities == []
    end

    test "skips entity tagging for photos" do
      state = %{
        document: %{document_type: "photo"},
        extraction: %{raw_text: ""},
        entities: [],
        system: %{errors: []}
      }

      assert {:ok, updated} = EntityTagger.run(state)
      assert updated.entities == []
    end

    test "extracts entities from contract text" do
      # Use the project's ETS-based Mock provider (not Mox)
      alias Subscore.Kernel.LLM.Providers.Mock

      Mock.set_response(fn _opts ->
        {:ok,
         %{
           content:
             Jason.encode!(%{
               entities: [
                 %{
                   type: "company",
                   value: "Example Systems",
                   confidence: 0.95,
                   role: "subcontractor",
                   source_page: 1,
                   source_text: "Example Systems"
                 },
                 %{
                   type: "amount",
                   value: "$125,000",
                   confidence: 0.90,
                   role: "contract_value",
                   source_page: 2,
                   source_text: "$125,000"
                 }
               ]
             }),
           usage: %{input_tokens: 100, output_tokens: 50}
         }}
      end)

      state = %{
        context: %{organization_id: "test-org"},
        document: %{document_type: "contract"},
        extraction: %{raw_text: "Example Systems agrees to perform work for $125,000..."},
        entities: [],
        system: %{errors: []}
      }

      assert {:ok, updated} = EntityTagger.run(state)
      assert length(updated.entities) == 2
      assert Enum.any?(updated.entities, &(&1.type == "company"))
      assert Enum.any?(updated.entities, &(&1.type == "amount"))
      assert Enum.all?(updated.entities, &Map.has_key?(&1, :source_page))
    end

    test "handles LLM error gracefully (non-fatal)" do
      alias Subscore.Kernel.LLM.Providers.Mock

      Mock.set_response(fn _opts ->
        {:error, :timeout}
      end)

      state = %{
        context: %{organization_id: "test-org"},
        document: %{document_type: "contract"},
        extraction: %{raw_text: "Some contract text..."},
        entities: [],
        system: %{errors: []}
      }

      assert {:ok, updated} = EntityTagger.run(state)
      assert Enum.any?(updated.system.errors, fn {phase, _} -> phase == :entity_tagger end)
    end
  end
end
