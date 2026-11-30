-- AlterTable
ALTER TABLE "events" ADD COLUMN IF NOT EXISTS "cover_image_url" TEXT;

-- CreateTable
CREATE TABLE IF NOT EXISTS "detected_faces" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "photo_id" UUID NOT NULL,
    "event_id" UUID NOT NULL,
    "embedding" vector(512) NOT NULL,
    "matched_profile_id" UUID,
    "bounding_box" JSONB,
    "confidence" DOUBLE PRECISION,
    "match_confidence" DOUBLE PRECISION,
    "matched_at" TIMESTAMP(3),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "detected_faces_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX IF NOT EXISTS "detected_faces_event_id_matched_profile_id_idx"
    ON "detected_faces"("event_id", "matched_profile_id");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "detected_faces_photo_id_idx"
    ON "detected_faces"("photo_id");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "detected_faces_embedding_hnsw"
    ON "detected_faces" USING hnsw ("embedding" vector_cosine_ops);

-- AddForeignKey
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'detected_faces_photo_id_fkey'
    ) THEN
        ALTER TABLE "detected_faces"
            ADD CONSTRAINT "detected_faces_photo_id_fkey"
            FOREIGN KEY ("photo_id") REFERENCES "photos"("id") ON DELETE CASCADE ON UPDATE CASCADE;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'detected_faces_event_id_fkey'
    ) THEN
        ALTER TABLE "detected_faces"
            ADD CONSTRAINT "detected_faces_event_id_fkey"
            FOREIGN KEY ("event_id") REFERENCES "events"("id") ON DELETE CASCADE ON UPDATE CASCADE;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'detected_faces_matched_profile_id_fkey'
    ) THEN
        ALTER TABLE "detected_faces"
            ADD CONSTRAINT "detected_faces_matched_profile_id_fkey"
            FOREIGN KEY ("matched_profile_id") REFERENCES "profiles"("id") ON DELETE SET NULL ON UPDATE CASCADE;
    END IF;
END $$;
