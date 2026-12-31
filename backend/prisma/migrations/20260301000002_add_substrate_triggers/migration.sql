-- Substrate PG Triggers — LISTEN/NOTIFY bridge for the contract event mesh
-- One trigger function for tables carrying organization_id directly (contracts).

CREATE OR REPLACE FUNCTION substrate_notify_org()
RETURNS trigger AS $$
DECLARE
  payload TEXT;
  table_op TEXT;
  old_status TEXT := NULL;
  new_status TEXT := NULL;
BEGIN
  table_op := TG_TABLE_NAME || '.' || CASE TG_OP
    WHEN 'INSERT' THEN 'created'
    WHEN 'UPDATE' THEN 'updated'
    WHEN 'DELETE' THEN 'deleted'
  END;

  -- Capture status changes (if column exists on table)
  IF TG_OP = 'UPDATE' THEN
    BEGIN
      EXECUTE format('SELECT ($1).status') USING OLD INTO old_status;
      EXECUTE format('SELECT ($1).status') USING NEW INTO new_status;
    EXCEPTION WHEN undefined_column THEN
      -- Table has no status column — skip status tracking
      NULL;
    END;
  END IF;

  payload := json_build_object(
    'event_type', table_op,
    'entity_id', NEW.id,
    'organization_id', NEW.organization_id,
    'operation', TG_OP,
    'changes', json_build_object(
      'old_status', old_status,
      'new_status', CASE WHEN TG_OP = 'INSERT' THEN NEW.status ELSE new_status END
    ),
    'truncated', false
  )::TEXT;

  -- pg_notify hard limit is 7999 bytes; guard at 7500
  IF length(payload) > 7500 THEN
    payload := json_build_object(
      'event_type', table_op,
      'entity_id', NEW.id,
      'organization_id', NEW.organization_id,
      'operation', TG_OP,
      'truncated', true
    )::TEXT;
  END IF;

  PERFORM pg_notify('substrate_events', payload);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;


-- ============================================
-- Attach trigger to contracts
-- Fires on INSERT or status change; streams to substrate_events via pg_notify.
-- ============================================
CREATE TRIGGER substrate_contracts
  AFTER INSERT OR UPDATE OF status
  ON contracts
  FOR EACH ROW
  EXECUTE FUNCTION substrate_notify_org();
