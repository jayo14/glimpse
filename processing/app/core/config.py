from typing import List, Union
from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """
    Application settings for the Glimpse processing service.
    Loads values from environment variables or a .env file.
    """
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore"
    )

    # Database & Redis
    DATABASE_URL: str
    REDIS_URL: str = "redis://localhost:6379/0"

    # Supabase Configuration
    SUPABASE_URL: str = ""
    SUPABASE_SERVICE_ROLE_KEY: str = ""

    # Supabase S3 / Storage Configuration
    SUPABASE_S3_ENDPOINT_URL: str
    SUPABASE_S3_ACCESS_KEY_ID: str
    SUPABASE_S3_SECRET_ACCESS_KEY: str
    STORAGE_BUCKET_NAME: str = "event-uploads"

    # ML Inference Settings
    FACE_SIMILARITY_THRESHOLD: float = 0.35
    FACE_DETECTION_THRESHOLD: float = 0.85
    FACE_EMBEDDING_DIM: int = 512
    FACE_MATCH_MARGIN: float = 0.05
    FACE_MIN_SIZE_RATIO: float = 0.04
    FACE_BLUR_THRESHOLD: float = 15.0
    FACE_MAX_PER_IMAGE: int = 20
    MODELS_DIR: str = "models"

    # Request protection
    MAX_SELFIE_BYTES: int = 12 * 1024 * 1024
    PROCESSING_WEBHOOK_SECRET: str = ""

    # CORS Configuration
    CORS_ORIGINS: List[str] = ["*"]

    @field_validator("CORS_ORIGINS", mode="before")
    @classmethod
    def assemble_cors_origins(cls, v: Union[str, List[str]]) -> List[str]:
        if isinstance(v, str) and not v.startswith("["):
            return [i.strip() for i in v.split(",")]
        elif isinstance(v, (list, str)):
            return v
        raise ValueError(v)


settings = Settings()
