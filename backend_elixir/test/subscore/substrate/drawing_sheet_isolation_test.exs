defmodule Subscore.Substrate.DrawingSheetIsolationTest do
  @moduledoc """
  Tenant-isolation tests (Trust Tier 1) for the drawing-index data layer.

  Regression for HARDENING-TODO A3: `list_drawing_sheets/2` and `detect_conflicts/2`
  must filter by organization_id as well as project_id. Before the fix they filtered
  by project_id alone, so a drawing sheet written under another org's project_id (the
  cross-tenant upload/pipeline path) surfaced to — and was counted for — the wrong
  organization. These tests pin the data-layer fix that closes the read leak
  independent of the controller-level upload guard.
  """
  use Subscore.DataCase, async: true

  alias Subscore.{Accounts, Projects, Substrate}

  setup do
    {:ok, org_a} = Accounts.create_organization(%{name: "Org A"})
    {:ok, org_b} = Accounts.create_organization(%{name: "Org B"})

    # Project P belongs to Org B. Org A has no legitimate access to it.
    {:ok, project} =
      Projects.create_project(%{"name" => "Shared Project P", "organization_id" => org_b.id})

    %{org_a: org_a, org_b: org_b, project: project}
  end

  defp sheet!(attrs) do
    {:ok, sheet} = Substrate.create_drawing_sheet(attrs)
    sheet
  end

  describe "list_drawing_sheets/2 is org-scoped" do
    test "returns only the given org's sheets when a foreign-org sheet shares the project_id",
         %{org_a: org_a, org_b: org_b, project: project} do
      # Legitimate: Org B's own sheet under its own project.
      legit =
        sheet!(%{
          "sheet_number" => "A-101",
          "project_id" => project.id,
          "organization_id" => org_b.id
        })

      # Injected: Org A attached a sheet to Org B's project (the A3 write path).
      injected =
        sheet!(%{
          "sheet_number" => "A-102",
          "project_id" => project.id,
          "organization_id" => org_a.id
        })

      # Org B (the project owner) sees only its own sheet, never the injected one.
      b_ids = project.id |> Substrate.list_drawing_sheets(org_b.id) |> Enum.map(& &1.id)
      assert legit.id in b_ids
      refute injected.id in b_ids

      # Org A sees only the sheet it owns, scoped to it.
      a_ids = project.id |> Substrate.list_drawing_sheets(org_a.id) |> Enum.map(& &1.id)
      assert injected.id in a_ids
      refute legit.id in a_ids
    end
  end

  describe "detect_conflicts/2 is org-scoped" do
    test "a foreign-org sheet with the same sheet number is not counted as a revision conflict",
         %{org_a: org_a, org_b: org_b, project: project} do
      # Org B has a single revision of sheet A-200 — no conflict within Org B.
      sheet!(%{
        "sheet_number" => "A-200",
        "revision" => "1",
        "project_id" => project.id,
        "organization_id" => org_b.id
      })

      # Org A injected a second "A-200" under the same project_id. If detect_conflicts
      # were not org-scoped, this foreign row would register as a revision conflict
      # for Org B (two revisions of the same sheet number).
      sheet!(%{
        "sheet_number" => "A-200",
        "revision" => "2",
        "project_id" => project.id,
        "organization_id" => org_a.id
      })

      # Org B has no real conflict — the foreign-org row must be excluded.
      assert Substrate.detect_conflicts(project.id, org_b.id) == []
    end
  end
end
