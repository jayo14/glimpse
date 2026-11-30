import { Router } from "express";
import {
  createEvent,
  requestUpload,
  requestProcessing,
  addCollaborator,
  checkGateAccess,
  listEvents,
  getEvent,
  getGallery,
  getStats,
  getPhotos,
} from "../controllers/event.controller.js";
import { requireAuth } from "../middleware/auth.middleware.js";

const router = Router();

router.post("/create", requireAuth, createEvent);
router.post("/verify-access", requireAuth, checkGateAccess);
router.get("/", requireAuth, listEvents);
router.get("/:eventId", requireAuth, getEvent);
router.get("/:eventId/gallery", requireAuth, getGallery);
router.get("/:eventId/stats", requireAuth, getStats);
router.get("/:eventId/photos", requireAuth, getPhotos);
router.post("/:eventId/media-upload", requireAuth, requestUpload);
router.post("/:eventId/photos/:photoId/process", requireAuth, requestProcessing);
router.post("/:eventId/collaborators", requireAuth, addCollaborator);

export default router;
