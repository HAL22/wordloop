import os
from functools import lru_cache

from pydantic import AliasChoices, Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=(".env", "backend/.env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = Field(default="wordloop-api", alias="APP_NAME")
    environment: str = Field(default="development", alias="ENVIRONMENT")
    log_level: str = Field(default="INFO", alias="LOG_LEVEL")
    api_prefix: str = Field(default="/api/v1", alias="API_PREFIX")

    gcp_project_id: str = Field(
        default="wordloop-497012",
        validation_alias=AliasChoices("GCP_PROJECT_ID", "project_id"),
    )
    gcp_project_number: str = Field(
        default="617514678877",
        validation_alias=AliasChoices("GCP_PROJECT_NUMBER", "project_number"),
    )
    firebase_bundle_id: str = Field(
        default="com.falteinstudio.wordloop",
        validation_alias=AliasChoices("FIREBASE_BUNDLE_ID", "bundle_id"),
    )

    vertex_ai_location: str = Field(default="global", alias="VERTEX_AI_LOCATION")
    vertex_ai_model: str = Field(default="gemini-3.5-flash", alias="VERTEX_AI_MODEL")
    ai_provider: str = Field(default="vertex", alias="AI_PROVIDER")

    worker_secret: str = Field(default="dev-worker-secret", alias="WORKER_SECRET")

    memory_score_recovery_threshold: float = 0.45
    quiz_follow_up_threshold: float = 0.70
    max_quizzes_per_word: int = 10
    max_consecutive_low_scores: int = 10
    quiz_engagement_threshold: float = 0.6
    ai_max_retries: int = 3
    notification_max_retries: int = 3

    @property
    def running_on_cloud_run(self) -> bool:
        return bool(os.environ.get("K_SERVICE"))

    @property
    def allow_dev_tokens(self) -> bool:
        """Local-only fake Bearer tokens. Never accepted on Cloud Run."""
        if self.running_on_cloud_run:
            return False
        return self.environment.lower() in {"development", "dev", "local"}

    @property
    def is_development(self) -> bool:
        return self.allow_dev_tokens

    @property
    def use_mock_ai(self) -> bool:
        return self.ai_provider.lower() in {"mock", "local", "offline"}


@lru_cache
def get_settings() -> Settings:
    return Settings()
