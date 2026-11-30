# Glimpse API Reference

This document provides a comprehensive overview of the APIs used in the Glimpse project. The system consists of two primary backend services:

1.  **Node.js API (`api/`):** Handles user authentication, event management, and business logic.
2.  **FastAPI Processing Service (`processing/`):** Handles ML-heavy tasks like face detection, embedding generation, and background processing.

---

## 1. Node.js API

The Node.js API is the primary entry point for the frontend and mobile applications. It uses Swagger for interactive documentation.

-   **Base URL:** `/api/v1`
-   **Interactive Documentation:** `/api-docs` (Available when the server is running)

### Authentication
Most endpoints require authentication using Supabase JWT.
-   **Header:** `Authorization: Bearer <JWT_TOKEN>`
-   **Refresh Mechanism:** Uses the `/auth/refresh` endpoint to rotate tokens.

### Main Modules
-   **Auth:** Registration, login, password reset, and OAuth (Google). Mobile clients receive `access_token` **and** `refresh_token` in the response body (the web client also gets an httpOnly refresh cookie).
-   **User:** Profile management and role assignment.
-   **Event:** Event creation, media upload requests (signed URLs), upload-completion processing, guest gallery, event detail, host stats, and collaborator management.
-   **Waitlist:** Public endpoint for early access signups.

### Recognition-related endpoints

| Method | Path | Purpose |
| --- | --- | --- |
| `POST` | `/event/:eventId/media-upload?filename=...` | Creates the photo row and returns a signed upload URL, storage path, and `photoId`. |
| `POST` | `/event/:eventId/photos/:photoId/process` | Called **after** the file PUT succeeds. Enqueues detection/matching in the worker. |
| `GET` | `/event/:eventId` | Event detail, access flags, guest count, and shot usage. |
| `GET` | `/event/:eventId/gallery` | Photos matched to the authenticated guest, with short-lived signed URLs. |
| `GET` | `/event/:eventId/stats` | Host/photographer counters (queued, completed, failed, faces, matches, guests). |
| `GET` | `/event/:eventId/photos` | Host/photographer photo index with processing status and face counts. |

---

## 2. FastAPI Processing Service

The processing service handles computationally expensive operations. It interacts with the Node.js API via webhooks and background jobs (using Redis/ARQ).

-   **Base URL:** `http://localhost:8000` (Default development port)

### Endpoints

#### `GET /health`
Returns the health status of the service, including database and Redis connectivity.

-   **Response (200):**
    ```json
    {
      "status": "healthy",
      "checks": {
        "database": true,
        "redis": true,
        "face_engine_loaded": true
      }
    }
    ```

#### `POST /api/v1/process/selfie`
Used for synchronous guest selfie onboarding. Detects a face, stores the embedding, and immediately matches the guest against photos already processed for the event (so late joiners still see their gallery).

-   **Content-Type:** `multipart/form-data`
-   **Request Body:**
    -   `profile_id` (string): Unique identifier for the guest.
    -   `event_id` (string): The event they are joining.
    -   `file` (file): The selfie image.
-   **Success Response (200):** `{"status": "success", "storage_path": "selfies/...", "matched_faces": 3}`
-   **Error Responses:**
    -   `400`: No face detected, multiple faces detected, invalid image, or empty file.
    -   `413`: Selfie exceeds `MAX_SELFIE_BYTES`.
    -   `500`: Internal server error during storage or database write.

Selfies are quality-gated: the engine rejects low-confidence, tiny, blurry, or wrong-dimension faces before writing an embedding.

#### `POST /api/v1/process/webhook`
Webhook called by the Node.js API **after** the client finishes uploading a photo, to enqueue face detection and matching. If `PROCESSING_WEBHOOK_SECRET` is set, the request must include a matching `X-Internal-Key` header.

-   **Content-Type:** `application/json`
-   **Request Body:**
    ```json
    {
      "photo_id": "uuid",
      "event_id": "uuid",
      "storage_path": "path/to/photo.jpg"
    }
    ```
-   **Success Response (200):**
    ```json
    {
      "status": "enqueued",
      "photo_id": "uuid"
    }
    ```
-   **Error Responses:**
    -   `503`: Redis service unavailable.
    -   `500`: Failed to enqueue background job.

---

## 3. Architecture & Data Flow

1.  **Media Upload:** The client requests a signed URL from the Node.js API (`/event/:eventId/media-upload`). The API creates a `PENDING` photo row and returns `photoId`.
2.  **Upload:** The client PUTs the file directly to S3/Supabase Storage.
3.  **Trigger:** The client calls `/event/:eventId/photos/:photoId/process`; the Node.js API forwards the job to the Processing Service webhook (`/api/v1/process/webhook`).
4.  **Processing:** The Processing Service enqueues an ARQ job.
5.  **Job Execution:** The worker downloads the image, detects quality-passing faces, replaces any previous face rows for the photo, generates normalized embeddings, and matches them against registered guests using pgvector cosine distance plus an ambiguity margin.
6.  **Discovery:** The guest app polls `GET /event/:eventId/gallery` for matched photos; host dashboards poll `GET /event/:eventId/stats`.

### Storage bucket

The API and worker must use the same `STORAGE_BUCKET_NAME` (default `event-uploads`). A mismatch causes the worker to fail downloading an otherwise successful upload.
