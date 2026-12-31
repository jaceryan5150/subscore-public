-- CreateTable: substrate_events
CREATE TABLE "substrate_events" (
    "id" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "source" TEXT NOT NULL,
    "organization_id" TEXT NOT NULL,
    "entity_type" TEXT NOT NULL,
    "entity_id" TEXT NOT NULL,
    "actor_id" TEXT,
    "data" JSONB NOT NULL,
    "correlation_id" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "substrate_events_pkey" PRIMARY KEY ("id")
);

-- CreateIndex: substrate_events
CREATE INDEX "substrate_events_organization_id_created_at_idx" ON "substrate_events"("organization_id", "created_at");
CREATE INDEX "substrate_events_organization_id_type_idx" ON "substrate_events"("organization_id", "type");
CREATE INDEX "substrate_events_entity_type_entity_id_idx" ON "substrate_events"("entity_type", "entity_id");

-- AddForeignKey
ALTER TABLE "substrate_events" ADD CONSTRAINT "substrate_events_organization_id_fkey" FOREIGN KEY ("organization_id") REFERENCES "organizations"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
