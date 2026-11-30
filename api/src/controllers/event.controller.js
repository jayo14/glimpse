import * as EventService from "../services/event.service.js";
import {
  createEventSchema,
  signUploadSchema,
  checkGateAccessSchema,
  addCollaboratorSchema,
} from "../validators/event.validators.js";
import logger from "../utils/logger.js";

export const createEvent = async (req, res) => {
  const parsed = createEventSchema.safeParse(req.body);
  if (!parsed.success) {
    return res
      .status(400)
      .json({
        message: "Validation failed",
        errors: parsed.error.flatten().fieldErrors,
      });
  }

  try {
    const event = await EventService.createNewEvent(req.user.id, parsed.data);
    return res
      .status(201)
      .json({ message: "Event created successfully", event });
  } catch (error) {
    logger.error(`createEvent controller error: ${error.message}`);
    return res
      .status(500)
      .json({ message: "Failed to construct event resource" });
  }
};

export const requestUpload = async (req, res) => {
  const { eventId } = req.params;
  const { filename } = req.query;
  const role_type = req.body?.role_type || req.query?.role_type;

  if (!filename) {
    return res
      .status(400)
      .json({ message: "Missing required filename query parameter" });
  }

  try {
    const payload = await EventService.fileUpload(req.user.id, {
      event_id: eventId,
      filename,
      role_type,
    });
    return res.status(200).json({
      uploadUrl: payload.upload_url,
      storagePath: payload.storage_path,
      photoId: payload.photo_id,
      metrics: payload.metrics,
    });
  } catch (error) {
    logger.error(`requestUploadSignature error: ${error.message}`);
    if (
      error.message.includes("inactive") ||
      error.message.includes("registered") ||
      error.message.includes("exhausted") ||
      error.message.includes("limit")
    ) {
      return res.status(403).json({ message: error.message });
    }
    return res
      .status(500)
      .json({ message: "Failed to allocate upload signature channel" });
  }
};

/**
 * The uploader calls this after the file PUT completes, so the worker never
 * reads a partially uploaded object.
 */
export const requestProcessing = async (req, res) => {
  const { eventId, photoId } = req.params;

  try {
    const result = await EventService.requestProcessing(req.user.id, {
      eventId,
      photoId,
    });
    return res.status(202).json({
      message: "Photo queued for recognition",
      ...result,
    });
  } catch (error) {
    logger.error(`requestProcessing controller error: ${error.message}`);
    if (error.message.includes("not found")) {
      return res.status(404).json({ message: error.message });
    }
    if (error.message.includes("access") || error.message.includes("belong")) {
      return res.status(403).json({ message: error.message });
    }
    return res
      .status(500)
      .json({ message: "Failed to queue photo for processing" });
  }
};

export const listEvents = async (req, res) => {
  try {
    const events = await EventService.listEvents(req.user.id);
    return res.status(200).json({ events });
  } catch (error) {
    logger.error(`listEvents controller error: ${error.message}`);
    return res.status(500).json({ message: "Failed to load your events" });
  }
};

export const getEvent = async (req, res) => {
  const { eventId } = req.params;

  try {
    const event = await EventService.getEventDetails(req.user.id, eventId);
    return res.status(200).json({ event });
  } catch (error) {
    logger.error(`getEvent controller error: ${error.message}`);
    if (error.message.includes("not found")) {
      return res.status(404).json({ message: error.message });
    }
    return res.status(500).json({ message: "Failed to load event" });
  }
};

export const getGallery = async (req, res) => {
  const { eventId } = req.params;

  try {
    const gallery = await EventService.getGuestGallery(req.user.id, eventId);
    return res.status(200).json(gallery);
  } catch (error) {
    logger.error(`getGallery controller error: ${error.message}`);
    if (error.message.includes("not registered")) {
      return res.status(403).json({ message: error.message });
    }
    return res.status(500).json({ message: "Failed to load gallery" });
  }
};

export const getStats = async (req, res) => {
  const { eventId } = req.params;

  try {
    const stats = await EventService.getEventStats(req.user.id, eventId);
    return res.status(200).json({ stats });
  } catch (error) {
    logger.error(`getStats controller error: ${error.message}`);
    if (error.message.includes("Only the host")) {
      return res.status(403).json({ message: error.message });
    }
    return res.status(500).json({ message: "Failed to load event stats" });
  }
};

export const getPhotos = async (req, res) => {
  const { eventId } = req.params;

  try {
    const photos = await EventService.getEventPhotos(req.user.id, eventId);
    return res.status(200).json(photos);
  } catch (error) {
    logger.error(`getPhotos controller error: ${error.message}`);
    if (error.message.includes("Only the host")) {
      return res.status(403).json({ message: error.message });
    }
    return res.status(500).json({ message: "Failed to load event photos" });
  }
};

export const addCollaborator = async (req, res) => {
  const { eventId } = req.params;
  const parsed = addCollaboratorSchema.safeParse(req.body);

  if (!parsed.success) {
    return res
      .status(400)
      .json({
        message: "Validation failed",
        errors: parsed.error.flatten().fieldErrors,
      });
  }

  try {
    const collaborator = await EventService.inviteCollaborator(
      eventId,
      parsed.data.email,
    );
    return res
      .status(200)
      .json({ message: "Collaborator added successfully", collaborator });
  } catch (error) {
    logger.error(`addCollaborator controller error: ${error.message}`);
    return res
      .status(500)
      .json({
        message: error.message || "Failed to add collaborator to event",
      });
  }
};

export const checkGateAccess = async (req, res) => {
  try {
    const event_id = req.body.event_id;
    const token = req.body.token;

    const currentUserId = req.user ? req.user.id : null;

    const accessData = await EventService.verifyGateAccess(currentUserId, {
      event_id,
      token,
    });

    return res.status(200).json({ message: "Access granted", ...accessData });
  } catch (error) {
    logger.error(`checkGateAccess controller error: ${error.message}`);
    return res
      .status(403)
      .json({
        message: error.message || "Access denied to this event gateway.",
      });
  }
};
