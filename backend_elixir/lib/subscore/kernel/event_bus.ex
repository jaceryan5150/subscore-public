defmodule Subscore.Kernel.EventBus do
  @moduledoc """
  Convenience wrapper around Phoenix PubSub for domain events.
  Provides typed event broadcasting with consistent structure.
  """

  alias Subscore.Repo
  alias Subscore.Substrate.SubstrateEvent

  @pubsub Subscore.PubSub

  @doc "Subscribe to events for a topic."
  @spec subscribe(String.t()) :: :ok | {:error, term()}
  def subscribe(topic) do
    Phoenix.PubSub.subscribe(@pubsub, topic)
  end

  @doc "Broadcast a domain event."
  @spec broadcast(String.t(), map()) :: :ok | {:error, term()}
  def broadcast(topic, event) when is_map(event) do
    enriched =
      Map.merge(event, %{
        timestamp: DateTime.utc_now(),
        event_id: Ecto.UUID.generate()
      })

    Phoenix.PubSub.broadcast(@pubsub, topic, enriched)
  end

  @doc "Persist an event to substrate_events and broadcast via PubSub."
  @spec persist_and_broadcast(String.t(), String.t(), map()) ::
          {:ok, Subscore.Substrate.SubstrateEvent.t()} | {:error, Ecto.Changeset.t()}
  def persist_and_broadcast(org_id, domain, event) when is_map(event) do
    event_attrs = %{
      organization_id: org_id,
      type: Map.get(event, :type, "unknown"),
      source: Map.get(event, :source, "system"),
      entity_type: Map.get(event, :entity_type),
      entity_id: Map.get(event, :entity_id),
      data: Map.get(event, :data, %{}),
      correlation_id: Map.get(event, :correlation_id)
    }

    case Subscore.Substrate.emit_event(event_attrs) do
      {:ok, saved_event} ->
        topic = org_topic(org_id, domain)
        broadcast(topic, event)
        {:ok, saved_event}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  @doc """
  Batch persist a list of signals and broadcast a single summary event.

  Uses Repo.insert_all for a single DB round-trip regardless of signal
  count. Suitable for high-volume connector syncs. Broadcasts one batch
  event after insert rather than one event per signal.
  """
  @spec persist_and_broadcast_batch(String.t(), String.t(), [map()]) :: :ok
  def persist_and_broadcast_batch(_org_id, _domain, []), do: :ok

  def persist_and_broadcast_batch(org_id, domain, signals) when is_list(signals) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    event_rows =
      Enum.map(signals, fn signal ->
        %{
          id: Ecto.UUID.generate(),
          organization_id: org_id,
          type: Map.get(signal, :type, "unknown"),
          source: Map.get(signal, :source, "system"),
          entity_type: Map.get(signal, :entity_type),
          entity_id: Map.get(signal, :entity_id),
          data: Map.get(signal, :data, %{}),
          correlation_id: Map.get(signal, :correlation_id),
          created_at: now
        }
      end)

    Repo.insert_all(SubstrateEvent, event_rows)

    # Broadcast one summary event — downstream consumers get the count,
    # not individual signal fan-out, which can overwhelm PubSub at scale.
    topic = org_topic(org_id, domain)

    broadcast(topic, %{
      type: "#{domain}.batch_received",
      source: "system",
      data: %{count: length(signals)}
    })

    :ok
  end

  @doc "Build a topic string for an organization's domain events."
  @spec org_topic(String.t(), String.t()) :: String.t()
  def org_topic(org_id, domain), do: "org:#{org_id}:#{domain}"
end
