defmodule Subscore.Substrate.ClassifierTest do
  use Subscore.DataCase, async: false

  alias Subscore.Substrate.Classifier

  describe "classify_by_filename/1" do
    test "detects contracts" do
      assert Classifier.classify_by_filename("Subcontract Agreement.pdf") ==
               {:ok, "contract", 0.8}

      assert Classifier.classify_by_filename("HVAC_contract_v2.pdf") == {:ok, "contract", 0.8}
    end

    test "detects drawings" do
      assert Classifier.classify_by_filename("A101 - Floor Plan.pdf") == {:ok, "drawing", 0.7}

      assert Classifier.classify_by_filename("S-200 Foundation Details.pdf") ==
               {:ok, "drawing", 0.7}

      assert Classifier.classify_by_filename("M301.pdf") == {:ok, "drawing", 0.7}
    end

    test "detects specs" do
      assert Classifier.classify_by_filename("Section 23 0000 HVAC.pdf") == {:ok, "spec", 0.7}
      assert Classifier.classify_by_filename("Division 26 Electrical.pdf") == {:ok, "spec", 0.7}
    end

    test "detects estimates" do
      assert Classifier.classify_by_filename("Cost Estimate Rev 3.xlsx") == {:ok, "estimate", 0.7}
      assert Classifier.classify_by_filename("bid_proposal.pdf") == {:ok, "estimate", 0.7}
    end

    test "detects change orders" do
      assert Classifier.classify_by_filename("Change Order #3.pdf") == {:ok, "change_order", 0.8}

      assert Classifier.classify_by_filename("CO-005 additional framing.pdf") ==
               {:ok, "change_order", 0.8}
    end

    test "detects RFIs" do
      assert Classifier.classify_by_filename("RFI 042 - Column Grid.pdf") == {:ok, "rfi", 0.8}
    end

    test "returns unknown for unrecognized files" do
      assert Classifier.classify_by_filename("random_notes.pdf") == {:ok, "unknown", 0.0}
    end
  end

  describe "classify_by_content/3" do
    setup do
      alias Subscore.Kernel.LLM.Providers.Mock, as: LLMMock
      LLMMock.clear_response()
      on_exit(fn -> LLMMock.clear_response() end)
      :ok
    end

    test "classifies document using LLM response" do
      alias Subscore.Kernel.LLM.Providers.Mock, as: LLMMock

      LLMMock.set_response(
        {:ok,
         %{
           content: Jason.encode!(%{document_type: "contract", confidence: 0.9}),
           usage: %{input_tokens: 100, output_tokens: 10}
         }}
      )

      assert {:ok, "contract", 0.9} =
               Classifier.classify_by_content(
                 "This agreement is entered into between...",
                 "project-docs.pdf",
                 Ecto.UUID.generate()
               )
    end

    test "normalizes type variants" do
      alias Subscore.Kernel.LLM.Providers.Mock, as: LLMMock

      LLMMock.set_response(
        {:ok,
         %{
           content: Jason.encode!(%{document_type: "specification", confidence: 0.85}),
           usage: %{input_tokens: 100, output_tokens: 10}
         }}
      )

      assert {:ok, "spec", 0.85} =
               Classifier.classify_by_content(
                 "CSI Division 03...",
                 "specs.pdf",
                 Ecto.UUID.generate()
               )
    end

    test "returns unknown for unrecognized types" do
      alias Subscore.Kernel.LLM.Providers.Mock, as: LLMMock

      LLMMock.set_response(
        {:ok,
         %{
           content: Jason.encode!(%{document_type: "invoice", confidence: 0.8}),
           usage: %{input_tokens: 100, output_tokens: 10}
         }}
      )

      assert {:ok, "unknown", 0.0} =
               Classifier.classify_by_content(
                 "Invoice #123",
                 "invoice.pdf",
                 Ecto.UUID.generate()
               )
    end

    test "returns unknown on LLM error" do
      alias Subscore.Kernel.LLM.Providers.Mock, as: LLMMock
      LLMMock.set_response({:error, :timeout})

      assert {:ok, "unknown", 0.0} =
               Classifier.classify_by_content("text", "file.pdf", Ecto.UUID.generate())
    end

    test "returns unknown on invalid JSON response" do
      alias Subscore.Kernel.LLM.Providers.Mock, as: LLMMock

      LLMMock.set_response(
        {:ok,
         %{
           content: "This looks like a contract",
           usage: %{input_tokens: 100, output_tokens: 10}
         }}
      )

      assert {:ok, "unknown", 0.0} =
               Classifier.classify_by_content("text", "file.pdf", Ecto.UUID.generate())
    end
  end
end
