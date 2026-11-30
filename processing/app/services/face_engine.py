import threading
import logging
import cv2
import numpy as np
from insightface.app import FaceAnalysis
import os
import time
import io
from PIL import Image
from app.core.config import settings

logger = logging.getLogger(__name__)


class FaceEngine:
    """
    Singleton class for ML inference using InsightFace for face detection and embedding extraction.
    Implements a lazy initialization pattern.
    """
    _instance = None
    _lock = threading.Lock()

    def __new__(cls):
        with cls._lock:
            if cls._instance is None:
                cls._instance = super(FaceEngine, cls).__new__(cls)
                cls._instance._app = None
                cls._instance._init_lock = threading.Lock()
        return cls._instance

    @property
    def app(self):
        if self._app is None:
            with self._init_lock:
                if self._app is None:
                    self.prepare_engine()
        return self._app

    def prepare_engine(self, ctx_id: int = -1, det_size: tuple = (640, 640)):
        """
        Initializes the InsightFace model, downloads if missing, and warms up the engine.
        ctx_id: -1 for CPU, >= 0 for GPU ID.
        """
        try:
            model_path = os.path.abspath(settings.MODELS_DIR)
            model_name = os.getenv('INSIGHTFACE_MODEL_NAME', 'buffalo_l')

            logger.info(f"Initializing FaceAnalysis with root: {model_path}, model: {model_name}")

            # providers can be customized via env if needed, defaulting to CPU
            providers = os.getenv('ONNXRUNTIME_PROVIDERS', 'CPUExecutionProvider').split(',')

            app = FaceAnalysis(
                name=model_name,
                root=model_path,
                providers=providers
            )

            # This will download the model if not found in root/models/
            app.prepare(ctx_id=ctx_id, det_size=det_size)

            # Warm up with a dummy image to trigger internal allocations and reduce latency
            logger.info("Warming up FaceEngine...")
            dummy_img = np.zeros((*det_size, 3), dtype=np.uint8)
            app.get(dummy_img)

            self._app = app
            logger.info("FaceEngine initialization and warm-up complete.")

        except Exception as e:
            logger.error(f"Failed to initialize FaceEngine: {e}")
            raise

    def scrub_exif(self, img_bytes: bytes) -> bytes:
        """
        Removes EXIF metadata from image bytes using Pillow.
        """
        try:
            img = Image.open(io.BytesIO(img_bytes))
            data = list(img.getdata())
            img_without_exif = Image.new(img.mode, img.size)
            img_without_exif.putdata(data)

            output = io.BytesIO()
            # Preserve format if possible, otherwise default to JPEG
            fmt = img.format if img.format else 'JPEG'
            img_without_exif.save(output, format=fmt)
            return output.getvalue()
        except Exception as e:
            logger.warning(f"Failed to scrub EXIF: {e}. Returning original bytes.")
            return img_bytes

    @staticmethod
    def _normalized_embedding(face) -> list[float] | None:
        """
        Extracts a unit-length embedding from an InsightFace result.

        ArcFace ships a pre-normalized embedding, but older models / custom
        packs may not. Normalizing here keeps cosine distance comparable
        regardless of which model produced the vector.
        """
        embedding = getattr(face, "normed_embedding", None)
        if embedding is None:
            embedding = getattr(face, "embedding", None)
        if embedding is None:
            return None

        vector = np.asarray(embedding, dtype=np.float32).reshape(-1)
        if vector.size != settings.FACE_EMBEDDING_DIM:
            logger.warning(
                "Discarding face with embedding dimension %s (expected %s)",
                vector.size,
                settings.FACE_EMBEDDING_DIM,
            )
            return None

        norm = float(np.linalg.norm(vector))
        if not np.isfinite(norm) or norm < 1e-8:
            return None

        return (vector / norm).tolist()

    @staticmethod
    def _blur_variance(crop: np.ndarray) -> float:
        """
        Laplacian variance of a face crop. Lower values mean a softer,
        harder-to-recognise face. Only measured on crops large enough to
        produce a meaningful score.
        """
        if crop.size == 0 or min(crop.shape[:2]) < 32:
            return float("inf")
        gray = cv2.cvtColor(crop, cv2.COLOR_BGR2GRAY)
        return float(cv2.Laplacian(gray, cv2.CV_64F).var())

    def process_image(self, img_bytes: bytes) -> list[dict]:
        """
        Decodes image bytes, detects faces, filters low-quality detections,
        and extracts normalized embeddings.

        Returns a list of dicts containing bbox, det_score, embedding,
        blur_variance, and face_ratio. Results are ordered by detection
        confidence (best first).
        """
        start_time = time.perf_counter()

        try:
            # Scrub EXIF for security/privacy
            clean_bytes = self.scrub_exif(img_bytes)

            # Convert raw bytes to numpy array for OpenCV without disk writes
            nparr = np.frombuffer(clean_bytes, np.uint8)
            img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)

            if img is None:
                logger.warning("Failed to decode image. Potential corruption or invalid format.")
                return []

            image_height, image_width = img.shape[:2]
            shortest_side = max(1, min(image_height, image_width))

            # Perform inference
            faces = self.app.get(img)

            results = []
            rejected = {"low_score": 0, "small": 0, "blurry": 0, "bad_embedding": 0}

            for face in faces:
                # Filter by detection confidence (det_score)
                if face.det_score < settings.FACE_DETECTION_THRESHOLD:
                    rejected["low_score"] += 1
                    continue

                bbox = [int(coord) for coord in face.bbox]
                x1, y1, x2, y2 = bbox
                face_width = max(0, x2 - x1)
                face_height = max(0, y2 - y1)

                # Ignore tiny background faces: they cannot produce a reliable
                # identity match and mostly generate false positives.
                face_ratio = min(face_width, face_height) / shortest_side
                if face_ratio < settings.FACE_MIN_SIZE_RATIO:
                    rejected["small"] += 1
                    continue

                # Reject motion-blurred / out-of-focus crops before they enter
                # the vector index.
                crop = img[max(0, y1):min(image_height, y2), max(0, x1):min(image_width, x2)]
                blur_variance = self._blur_variance(crop)
                if blur_variance < settings.FACE_BLUR_THRESHOLD:
                    rejected["blurry"] += 1
                    continue

                embedding = self._normalized_embedding(face)
                if embedding is None:
                    rejected["bad_embedding"] += 1
                    continue

                results.append({
                    "bbox": bbox,
                    "det_score": float(face.det_score),
                    "embedding": embedding,
                    "blur_variance": blur_variance,
                    "face_ratio": float(face_ratio),
                })

            # Keep the strongest faces only, so a crowd photo cannot flood the
            # vector index with hundreds of weak candidates.
            results.sort(key=lambda item: item["det_score"], reverse=True)
            results = results[: settings.FACE_MAX_PER_IMAGE]

            # Drop diagnostics before handing rows to the DB layer, but keep
            # the timing for logging.
            for result in results:
                result.pop("blur_variance", None)
                result.pop("face_ratio", None)

            inference_ms = (time.perf_counter() - start_time) * 1000
            logger.info(
                "Inference completed in %.1fms — %d face(s), %d accepted, rejected: %s",
                inference_ms,
                len(faces),
                len(results),
                rejected,
            )

            return results

        except Exception as e:
            logger.error(f"Error during image processing: {e}", exc_info=True)
            return []


# Thread-safe singleton accessor
face_engine = FaceEngine()
