-- Recognition pipeline: keep the face index, match metadata, and photo
-- status columns aligned with the API / worker contracts.

-- Profiles: face vector used for guest matching.
ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS face_embedding vector(512);

-- Events: fields used by the mobile event detail / cover upload flow.
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS location TEXT;
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS qr_code_url TEXT;
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS cover_image_url TEXT;
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS invite_token TEXT;
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT true;

-- Photos: processing lifecycle.
ALTER TABLE public.photos
    ADD COLUMN IF NOT EXISTS processing_status TEXT NOT NULL DEFAULT 'PENDING';

-- Guest registrations: selfie audit trail.
ALTER TABLE public.guest_registrations
    ADD COLUMN IF NOT EXISTS selfie_path TEXT;

-- Detected faces index.
CREATE TABLE IF NOT EXISTS public.detected_faces (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    photo_id UUID REFERENCES public.photos(id) ON DELETE CASCADE NOT NULL,
    event_id UUID REFERENCES public.events(id) ON DELETE CASCADE NOT NULL,
    embedding vector(512) NOT NULL,
    matched_profile_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    bounding_box JSONB,
    confidence DOUBLE PRECISION,
    match_confidence DOUBLE PRECISION,
    matched_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Bring older installs (0000_initial_schema) up to date.
ALTER TABLE public.detected_faces
    ADD COLUMN IF NOT EXISTS confidence DOUBLE PRECISION;
ALTER TABLE public.detected_faces
    ADD COLUMN IF NOT EXISTS match_confidence DOUBLE PRECISION;
ALTER TABLE public.detected_faces
    ADD COLUMN IF NOT EXISTS matched_at TIMESTAMP WITH TIME ZONE;

CREATE INDEX IF NOT EXISTS detected_faces_embedding_hnsw
    ON public.detected_faces USING hnsw (embedding vector_cosine_ops);

CREATE INDEX IF NOT EXISTS detected_faces_event_unmatched_idx
    ON public.detected_faces (event_id, matched_profile_id);

CREATE INDEX IF NOT EXISTS detected_faces_photo_idx
    ON public.detected_faces (photo_id);
