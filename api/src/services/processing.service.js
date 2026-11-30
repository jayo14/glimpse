import dotenv from "dotenv";
import logger from "../utils/logger.js";

dotenv.config();

const PROCESSING_URL = (
  process.env.PROCESSING_SERVICE_URL || "http://localhost:8000"
).replace(/\/+$/, "");

const WEBHOOK_TIMEOUT_MS = Number(
  process.env.PROCESSING_WEBHOOK_TIMEOUT_MS || 5000,
);

/**
 * Ask the FastAPI processing service to enqueue a photo for detection and
 * matching. This is deliberately best-effort: an upload should still succeed
 * if the ML worker is temporarily unavailable, and the photo remains PENDING
 * so it can be reprocessed later.
 */
export const enqueuePhotoProcessing = async ({
  photoId,
  eventId,
  storagePath,
}) => {
  if (!PROCESSING_URL) {
    logger.warn(
      "PROCESSING_SERVICE_URL is not set; skipping photo processing enqueue.",
    );
    return { enqueued: false, reason: "not_configured" };
  }

  const headers = { "Content-Type": "application/json" };
  if (process.env.PROCESSING_WEBHOOK_SECRET) {
    headers["X-Internal-Key"] = process.env.PROCESSING_WEBHOOK_SECRET;
  }

  try {
    const response = await fetch(`${PROCESSING_URL}/api/v1/process/webhook`, {
      method: "POST",
      headers,
      body: JSON.stringify({
        photo_id: photoId,
        event_id: eventId,
        storage_path: storagePath,
      }),
      signal: AbortSignal.timeout(WEBHOOK_TIMEOUT_MS),
    });

    if (!response.ok) {
      const detail = await response.text().catch(() => "");
      logger.error(
        `Processing enqueue failed (${response.status}) for photo ${photoId}: ${detail}`,
      );
      return { enqueued: false, reason: `http_${response.status}` };
    }

    logger.info(`Enqueued photo ${photoId} for processing.`);
    return { enqueued: true };
  } catch (error) {
    logger.error(
      `Processing enqueue request failed for photo ${photoId}: ${error.message}`,
    );
    return { enqueued: false, reason: "unreachable" };
  }
};
