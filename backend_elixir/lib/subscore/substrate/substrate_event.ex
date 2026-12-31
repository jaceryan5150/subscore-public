defmodule Subscore.Substrate.SubstrateEvent do
  @moduledoc """
  An event in the substrate event mesh.

  Records document lifecycle events (upload, classify, extract, embed, tag, link)
  and cross-context coordination signals. Events are append-only and correlated
  via correlation_id for pipeline tracing.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @event_types ~w(
    document.uploaded document.classified document.extracted
    document.embedded document.tagged document.linked
    drawing.indexed drawing.conflict_detected
    analysis.started analysis.completed analysis.failed
    integration.connected integration.disconnected integration.sync_started
    integration.sync_completed integration.sync_failed integration.webhook_received
    integration.email.received integration.email.sent integration.email.attachment_detected
    integration.calendar.event_created integration.calendar.event_updated integration.calendar.event_cancelled
    integration.drive.file_modified integration.drive.file_removed
    integration.qb.invoice_synced integration.qb.payment_synced integration.qb.estimate_synced
    integration.qb.customer_synced integration.qb.vendor_synced
    integration.bluebeam.session_synced integration.bluebeam.markup_synced
    integration.bluebeam.rfi_markup integration.bluebeam.punch_markup
    integration.bluebeam.document_synced
  )

  @source_types ~w(api pipeline agent user system sync)

  @create_fields [
    :type,
    :source,
    :entity_type,
    :entity_id,
    :actor_id,
    :data,
    :correlation_id,
    :organization_id
  ]

  schema "substrate_events" do
    field :type, :string
    field :source, :string
    field :entity_type, :string
    field :entity_id, :string
    field :actor_id, :string
    field :data, :map, default: %{}
    field :correlation_id, :string

    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id

    timestamps(inserted_at: :created_at, updated_at: false, type: :naive_datetime)
  end

  @doc "Changeset for creating a substrate event. Events are immutable after creation."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(event, attrs) do
    event
    |> cast(attrs, @create_fields)
    |> validate_required([:type, :source, :organization_id])
    |> validate_inclusion(:type, @event_types)
    |> validate_inclusion(:source, @source_types)
    |> foreign_key_constraint(:organization_id)
    |> Subscore.Schema.maybe_put_id()
  end
end
