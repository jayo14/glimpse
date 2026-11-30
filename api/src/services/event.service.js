import dotenv from "dotenv";
import crypto from "crypto";
import prisma from "../utils/prisma.js";
import { supabase } from "../utils/supabase.js";
import logger from "../utils/logger.js";
import { enqueuePhotoProcessing } from "./processing.service.js";

dotenv.config();

const STORAGE_BUCKET = process.env.STORAGE_BUCKET_NAME || "event-uploads";
const SIGNED_URL_TTL_SECONDS = 60 * 60;

/**
 * Creates business events
 */
export const createNewEvent = async (hostId, eventData) => {
  const inviteToken = crypto.randomBytes(16).toString("hex");

  const event = await prisma.event.create({
    data: {
      hostId,
      title: eventData.title,
      description: eventData.description,
      location: eventData.location,
      guestPhotoLimit: eventData.guest_photo_limit,
      eventStart: eventData.event_start
        ? new Date(eventData.event_start)
        : null,
      eventEnd: eventData.event_end ? new Date(eventData.event_end) : null,
      inviteToken,
    },
  });

  // Generate public link
  const qrCodeUrl = `${process.env.FRONTEND_URL}/event/join/${event.id}?inviteToken=${inviteToken}`;

  return await prisma.event.update({
    where: { id: event.id },
    data: { qrCodeUrl },
  });
};

export const inviteCollaborator = async (eventId, email) => {
  // Find user by target email
  const user = await prisma.user.findUnique({ where: { email } });
  if (!user) {
    throw new Error("User with this email does not exist on Glimpse.");
  }

  // Append user directly to event collaborators table
  return await prisma.eventCollaborator.create({
    data: {
      eventId,
      photographerId: user.id,
    },
  });
};

export const verifyGateAccess = async (userId, { event_id, token }) => {
  if (!event_id && !token) {
    throw new Error("Missing event identifier or invitation token parameters.");
  }

  const event = await prisma.event.findFirst({
    where: {
      OR: [
        ...(event_id ? [{ id: event_id }] : []),
        ...(token ? [{ inviteToken: token }] : []),
      ],
    },
  });

  if (!event || !event.isActive) {
    throw new Error("This event link is no longer accepting portal entries.");
  }

  if (userId) {
    const existingRegistration = await prisma.guestRegistration.findUnique({
      where: { eventId_guestId: { eventId: event.id, guestId: userId } },
    });

    if (!existingRegistration) {
      await prisma.guestRegistration.create({
        data: {
          eventId: event.id,
          guestId: userId,
          shotsUsed: 0,
        },
      });
    }
  }

  return {
    eventId: event.id,
    title: event.title,
    inviteToken: event.inviteToken,
    limit: event.guest_photo_limit,
    isAuthenticatedGuest: !!userId,
  };
};

/**
 * Handle upload requests and evaluate track limits
 */
export const fileUpload = async (userId, { event_id, filename, role_type }) => {
  const event = await prisma.event.findUnique({ where: { id: event_id } });
  if (!event || !event.isActive) {
    throw new Error("Event context is inactive or invalid");
  }

  // Resolve the caller's role from their profile instead of trusting the
  // client. Guests are still subject to the event shot limit below.
  const profile = await prisma.profile.findUnique({
    where: { id: userId },
    select: { role: true },
  });
  const effectiveRole =
    profile?.role?.toUpperCase() || (role_type || "GUEST").toUpperCase();

  const isCoverUpload = filename.startsWith("cover_asset_");

  // Track and evaluate photo limits for GUEST accounts
  if (effectiveRole === "GUEST" && !isCoverUpload) {
    if (!userId) {
      throw new Error(
        "You must be authenticated to upload photos to this stream.",
      );
    }

    const registration = await prisma.guestRegistration.findUnique({
      where: { eventId_guestId: { eventId: event_id, guestId: userId } },
    });

    if (!registration) {
      throw new Error(
        "Guest profile is not registered as an attendee for this workspace.",
      );
    }

    // Dynamic evaluation check: limit of 0 means unlimited uploads allowed
    if (
      event.guestPhotoLimit > 0 &&
      registration.shotsUsed >= event.guestPhotoLimit
    ) {
      throw new Error(
        `Upload limit reached. You have exhausted your ${event.guestPhotoLimit} shots.`,
      );
    }
  }

  const sanitizedName = `${Date.now()}_${filename.replace(/\s+/g, "_")}`;
  let bucketFolder = "candid-lens";
  if (isCoverUpload) bucketFolder = "meta-branding";
  else if (effectiveRole === "PHOTOGRAPHER") bucketFolder = "raw-studio";

  const destinationStoragePath = `${event_id}/${bucketFolder}/${sanitizedName}`;

  const { data, error } = await supabase.storage
    .from(STORAGE_BUCKET)
    .createSignedUploadUrl(destinationStoragePath);

  if (error) {
    logger.error(`Supabase Signed Storage Error: ${error.message}`);
    throw error;
  }

  if (isCoverUpload) {
    await prisma.event.update({
      where: { id: event_id },
      data: { coverImageUrl: destinationStoragePath },
    });

    return {
      upload_url: data.signedUrl,
      storage_path: destinationStoragePath,
      photo_id: null,
      metrics: null,
    };
  }

  // Stage the photo row before the client uploads. Processing is triggered by
  // the client only after the PUT to storage succeeds (see requestProcessing),
  // otherwise the worker can download a partially written object.
  const photo = await prisma.photo.create({
    data: {
      eventId: event_id,
      uploadedBy: userId,
      roleType: effectiveRole === "PHOTOGRAPHER" ? "PHOTOGRAPHER" : "GUEST",
      storagePath: destinationStoragePath,
      processingStatus: "PENDING",
    },
  });

  if (effectiveRole === "GUEST" && userId) {
    await prisma.guestRegistration.update({
      where: { eventId_guestId: { eventId: event_id, guestId: userId } },
      data: { shotsUsed: { increment: 1 } },
    });
  }

  return {
    upload_url: data.signedUrl,
    storage_path: destinationStoragePath,
    photo_id: photo.id,
    metrics:
      effectiveRole === "GUEST"
        ? {
            limit: event.guestPhotoLimit,
            totalUploaded: 1,
          }
        : null,
  };
};

const getEventAccess = async (userId, eventId) => {
  const event = await prisma.event.findUnique({ where: { id: eventId } });
  if (!event) {
    throw new Error("Event not found");
  }

  const isHost = event.hostId === userId;
  const collaboration = isHost
    ? null
    : await prisma.eventCollaborator.findUnique({
        where: {
          eventId_photographerId: { eventId, photographerId: userId },
        },
      });

  return { event, isHost, isCollaborator: Boolean(collaboration) };
};

const createPhotoUrl = async (storagePath) => {
  if (!storagePath) return null;
  const { data, error } = await supabase.storage
    .from(STORAGE_BUCKET)
    .createSignedUrl(storagePath, SIGNED_URL_TTL_SECONDS);

  if (error) {
    logger.warn(`Could not sign photo ${storagePath}: ${error.message}`);
    return null;
  }

  return data.signedUrl;
};

/**
 * Called by the uploader after the file PUT succeeds. Verifies ownership and
 * asks the worker to detect faces and match the photo.
 */
export const requestProcessing = async (userId, { eventId, photoId }) => {
  const photo = await prisma.photo.findUnique({ where: { id: photoId } });
  if (!photo) {
    throw new Error("Photo not found");
  }

  if (photo.eventId !== eventId) {
    throw new Error("Photo does not belong to this event");
  }

  const { isHost, isCollaborator } = await getEventAccess(userId, eventId);
  const canProcess = isHost || isCollaborator || photo.uploadedBy === userId;

  if (!canProcess) {
    throw new Error("You do not have access to process this photo");
  }

  const result = await enqueuePhotoProcessing({
    photoId: photo.id,
    eventId: photo.eventId,
    storagePath: photo.storagePath,
  });

  return {
    photoId: photo.id,
    status: photo.processingStatus,
    enqueued: result.enqueued,
  };
};

/**
 * Events the caller hosts or collaborates on, newest first. Used by the
 * mobile album archive.
 */
export const listEvents = async (userId) => {
  const events = await prisma.event.findMany({
    where: {
      OR: [
        { hostId: userId },
        { collaborators: { some: { photographerId: userId } } },
      ],
    },
    orderBy: { createdAt: "desc" },
    include: {
      host: { select: { full_name: true } },
      _count: { select: { photos: true, registrations: true } },
    },
  });

  return Promise.all(
    events.map(async (event) => ({
      ...event,
      hostName: event.host?.full_name ?? "Host",
      host: undefined,
      photoCount: event._count.photos,
      guestCount: event._count.registrations,
      _count: undefined,
      coverUrl: event.coverImageUrl
        ? await createPhotoUrl(event.coverImageUrl)
        : null,
      isHost: event.hostId === userId,
    })),
  );
};

/**
 * Event detail used by the guest landing page and host dashboard.
 */
export const getEventDetails = async (userId, eventId) => {
  const { event, isHost, isCollaborator } = await getEventAccess(
    userId,
    eventId,
  );

  const registration = await prisma.guestRegistration.findUnique({
    where: { eventId_guestId: { eventId, guestId: userId } },
  });

  const [photoCount, guestCount] = await Promise.all([
    prisma.photo.count({ where: { eventId } }),
    prisma.guestRegistration.count({ where: { eventId } }),
  ]);

  return {
    id: event.id,
    title: event.title,
    description: event.description,
    location: event.location,
    eventStart: event.eventStart,
    eventEnd: event.eventEnd,
    qrCodeUrl: event.qrCodeUrl,
    inviteToken: event.inviteToken,
    isActive: event.isActive,
    guestPhotoLimit: event.guestPhotoLimit,
    photoCount,
    guestCount,
    isHost,
    isCollaborator,
    isRegisteredGuest: Boolean(registration),
    shotsUsed: registration?.shotsUsed ?? 0,
  };
};

/**
 * Photos matched to the authenticated guest, with short-lived signed URLs.
 * A photo can contain multiple faces belonging to the same guest, so results
 * are de-duplicated by photo id.
 */
export const getGuestGallery = async (userId, eventId) => {
  const registration = await prisma.guestRegistration.findUnique({
    where: { eventId_guestId: { eventId, guestId: userId } },
  });

  if (!registration) {
    throw new Error("Guest is not registered for this event");
  }

  const faces = await prisma.detectedFace.findMany({
    where: {
      eventId,
      matchedProfileId: userId,
      photo: { processingStatus: "COMPLETED" },
    },
    select: {
      matchConfidence: true,
      createdAt: true,
      photo: {
        select: {
          id: true,
          storagePath: true,
          takenAt: true,
          roleType: true,
        },
      },
    },
    orderBy: { createdAt: "desc" },
  });

  const byPhoto = new Map();
  for (const face of faces) {
    const current = byPhoto.get(face.photo.id);
    const confidence = face.matchConfidence ?? 0;
    if (!current || confidence > current.confidence) {
      byPhoto.set(face.photo.id, {
        photo: face.photo,
        confidence,
      });
    }
  }

  const photos = await Promise.all(
    Array.from(byPhoto.values()).map(async ({ photo, confidence }) => ({
      id: photo.id,
      url: await createPhotoUrl(photo.storagePath),
      storagePath: photo.storagePath,
      takenAt: photo.takenAt,
      roleType: photo.roleType,
      confidence,
    })),
  );

  return { eventId, count: photos.length, photos };
};

/**
 * Host / photographer dashboard counters.
 */
export const getEventStats = async (userId, eventId) => {
  const { isHost, isCollaborator } = await getEventAccess(userId, eventId);

  if (!isHost && !isCollaborator) {
    throw new Error("Only the host or a collaborator can view event stats");
  }

  const [totalPhotos, pending, processing, completed, failed, faces, matched, guests] =
    await prisma.$transaction([
      prisma.photo.count({ where: { eventId } }),
      prisma.photo.count({ where: { eventId, processingStatus: "PENDING" } }),
      prisma.photo.count({ where: { eventId, processingStatus: "PROCESSING" } }),
      prisma.photo.count({ where: { eventId, processingStatus: "COMPLETED" } }),
      prisma.photo.count({ where: { eventId, processingStatus: "FAILED" } }),
      prisma.detectedFace.count({ where: { eventId } }),
      prisma.detectedFace.count({
        where: { eventId, matchedProfileId: { not: null } },
      }),
      prisma.guestRegistration.count({ where: { eventId } }),
    ]);

  return {
    eventId,
    totalPhotos,
    pending,
    processing,
    completed,
    failed,
    detectedFaces: faces,
    matchedFaces: matched,
    guests,
  };
};

/**
 * Every photo in an event (host / photographer view).
 */
export const getEventPhotos = async (userId, eventId) => {
  const { isHost, isCollaborator } = await getEventAccess(userId, eventId);

  if (!isHost && !isCollaborator) {
    throw new Error("Only the host or a collaborator can view event photos");
  }

  const photos = await prisma.photo.findMany({
    where: { eventId },
    orderBy: { takenAt: "desc" },
    select: {
      id: true,
      storagePath: true,
      roleType: true,
      processingStatus: true,
      takenAt: true,
      _count: { select: { detectedFaces: true } },
    },
  });

  return {
    eventId,
    count: photos.length,
    photos: await Promise.all(
      photos.map(async (photo) => ({
        id: photo.id,
        url: await createPhotoUrl(photo.storagePath),
        storagePath: photo.storagePath,
        roleType: photo.roleType,
        processingStatus: photo.processingStatus,
        takenAt: photo.takenAt,
        faceCount: photo._count.detectedFaces,
      })),
    ),
  };
};
