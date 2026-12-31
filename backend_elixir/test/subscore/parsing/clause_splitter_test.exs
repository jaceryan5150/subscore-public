defmodule Subscore.Parsing.ClauseSplitterTest do
  use ExUnit.Case, async: true

  alias Subscore.Parsing.ClauseSplitter

  @sample_text """
  ARTICLE 1. INDEMNIFICATION

  The Contractor shall indemnify and hold harmless the Owner from and against all claims, damages, losses, and expenses arising out of or resulting from the performance of the Work, provided that such claims are attributable to bodily injury or property damage.

  ARTICLE 2. PAYMENT TERMS

  Payment shall be made within 30 days of receipt of invoice. Retainage of 10 percent shall be withheld from each progress payment until substantial completion of the Work.

  ARTICLE 3. TERMINATION

  Either party may terminate this Agreement for cause upon 30 days written notice if the other party materially breaches any provision and fails to cure within the notice period.
  """

  test "split/1 produces indexed clauses from contract text" do
    clauses = ClauseSplitter.split(@sample_text)
    assert length(clauses) >= 3

    first = hd(clauses)
    assert first.index == 0
    assert is_binary(first.text)
    assert String.length(first.text) >= 50
  end

  test "split/1 assigns sequential indices" do
    clauses = ClauseSplitter.split(@sample_text)
    indices = Enum.map(clauses, & &1.index)
    assert indices == Enum.to_list(0..(length(clauses) - 1))
  end

  test "split/1 filters out very short segments" do
    text = """
    Hi.

    The Contractor shall indemnify and hold harmless the Owner from and against all claims, damages, losses, and expenses.

    OK

    Payment shall be made within 30 days of receipt of properly submitted invoice documentation.
    """

    clauses = ClauseSplitter.split(text)
    texts = Enum.map(clauses, & &1.text)

    # Short segments "Hi." and "OK" should be filtered
    refute Enum.any?(texts, &(String.length(&1) < 50))
  end

  test "heading?/1 detects numbered headings" do
    assert ClauseSplitter.heading?("1. INDEMNIFICATION")
    assert ClauseSplitter.heading?("2) Payment Terms")
    assert ClauseSplitter.heading?("A. Scope of Work")
  end

  test "heading?/1 detects ALL-CAPS headings" do
    assert ClauseSplitter.heading?("INDEMNIFICATION")
    assert ClauseSplitter.heading?("PAYMENT TERMS")
  end

  test "heading?/1 detects ARTICLE/SECTION headers" do
    assert ClauseSplitter.heading?("ARTICLE 1. INDEMNIFICATION")
    assert ClauseSplitter.heading?("SECTION 3.2 Payment")
  end

  test "heading?/1 rejects normal text" do
    refute ClauseSplitter.heading?(
             "The contractor shall be responsible for all work performed under this agreement and shall maintain adequate insurance coverage."
           )
  end

  test "split/1 attaches headings to clause bodies" do
    clauses = ClauseSplitter.split(@sample_text)
    # At least some clauses should have detected headings
    headings = Enum.map(clauses, & &1.heading) |> Enum.reject(&is_nil/1)
    assert length(headings) > 0
  end
end
