from typing import List, Literal, Optional
from urllib.parse import urlparse

from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

DEFAULT_DEV_DATABASE_URL = "sqlite:///./dev.db"
VALID_LOG_LEVELS = {"DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"}
EnvironmentType = Literal["development", "staging", "production"]


class Settings(BaseSettings):
    PROJECT_NAME: str = "Personal Finance & Expense Analytics Platform API"
    ENVIRONMENT: EnvironmentType = "development"
    DATABASE_URL: Optional[str] = None
    SECRET_KEY: Optional[str] = None
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60 * 24 * 8
    ALLOWED_ORIGINS: str = ""
    LOG_LEVEL: str = "INFO"
    ENABLE_DOCS: Optional[bool] = None
    DB_CONNECT_TIMEOUT_SECONDS: Optional[int] = None
    DB_STATEMENT_TIMEOUT_MS: Optional[int] = None
    RATE_LIMIT_ENABLED: bool = False
    RATE_LIMIT_WINDOW_SECONDS: int = 60
    AUTH_RATE_LIMIT_PER_WINDOW: int = 20
    WRITE_HEAVY_RATE_LIMIT_PER_WINDOW: int = 10

    model_config = SettingsConfigDict(
        env_file=".env",
        env_ignore_empty=True,
        extra="ignore",
    )

    @field_validator(
        "DB_CONNECT_TIMEOUT_SECONDS",
        "DB_STATEMENT_TIMEOUT_MS",
        mode="after",
    )
    @classmethod
    def _validate_positive_optional_int(cls, value: Optional[int]) -> Optional[int]:
        if value is not None and value < 1:
            raise ValueError("Database timeout settings must be positive integers.")
        return value

    @field_validator(
        "RATE_LIMIT_WINDOW_SECONDS",
        "AUTH_RATE_LIMIT_PER_WINDOW",
        "WRITE_HEAVY_RATE_LIMIT_PER_WINDOW",
        mode="after",
    )
    @classmethod
    def _validate_positive_rate_limit_int(cls, value: int) -> int:
        if value < 1:
            raise ValueError("Rate limit settings must be positive integers.")
        return value

    @field_validator("ENVIRONMENT", mode="before")
    @classmethod
    def _normalize_environment(cls, value: object) -> str:
        if value is None:
            return "development"
        normalized = str(value).strip().lower()
        if normalized not in ("development", "staging", "production"):
            raise ValueError(
                "ENVIRONMENT must be one of: development, staging, production."
            )
        return normalized

    @field_validator("LOG_LEVEL", mode="before")
    @classmethod
    def _normalize_log_level(cls, value: object) -> str:
        if value is None:
            return "INFO"
        level = str(value).strip().upper()
        if level not in VALID_LOG_LEVELS:
            raise ValueError(f"LOG_LEVEL must be one of {sorted(VALID_LOG_LEVELS)}.")
        return level

    @model_validator(mode="after")
    def _validate_environment_constraints(self) -> "Settings":
        env = self.ENVIRONMENT
        raw_db = (self.DATABASE_URL or "").strip()

        if env == "development":
            self.DATABASE_URL = raw_db or DEFAULT_DEV_DATABASE_URL
        else:
            if not raw_db:
                raise ValueError(
                    f"DATABASE_URL is required when ENVIRONMENT='{env}'."
                )
            parsed = urlparse(raw_db)
            scheme = parsed.scheme.lower()
            if scheme.startswith("sqlite"):
                raise ValueError(
                    f"SQLite is not permitted when ENVIRONMENT='{env}'. Configure PostgreSQL."
                )
            if not any(
                scheme.startswith(prefix)
                for prefix in ("postgresql", "postgres")
            ):
                raise ValueError(
                    f"ENVIRONMENT='{env}' requires a PostgreSQL DATABASE_URL."
                )
            self.DATABASE_URL = raw_db

        # Parse and validate CORS origins early so unsafe wildcard+credentials cannot pass silently.
        origins = self.cors_origins
        for origin in origins:
            if origin != "*" and not (
                origin.startswith("http://") or origin.startswith("https://")
            ):
                raise ValueError(
                    f"Invalid CORS origin '{origin}'. Origins must include http:// or https://."
                )
            if env == "production" and origin == "*":
                raise ValueError(
                    "Wildcard CORS origin '*' is not allowed in production."
                )

        if self.SECRET_KEY is not None:
            stripped_key = self.SECRET_KEY.strip()
            self.SECRET_KEY = stripped_key or None

        if env in ("staging", "production") and self.SECRET_KEY is not None:
            if len(self.SECRET_KEY) < 32:
                raise ValueError(
                    f"SECRET_KEY must be at least 32 characters when ENVIRONMENT='{env}'."
                )

        return self

    @property
    def cors_origins(self) -> List[str]:
        if not self.ALLOWED_ORIGINS:
            return []
        return [
            origin.strip().rstrip("/")
            if origin.strip() != "*"
            else "*"
            for origin in self.ALLOWED_ORIGINS.split(",")
            if origin.strip()
        ]

    @property
    def cors_allow_credentials(self) -> bool:
        origins = self.cors_origins
        if not origins or "*" in origins:
            return False
        return True

    @property
    def docs_enabled(self) -> bool:
        if self.ENABLE_DOCS is not None:
            return self.ENABLE_DOCS
        return self.ENVIRONMENT != "production"

    def require_secret_key(self) -> str:
        key = (self.SECRET_KEY or "").strip()
        if not key:
            raise RuntimeError(
                "SECRET_KEY environment variable is required to start the API or process JWT tokens."
            )
        if self.ENVIRONMENT in ("staging", "production") and len(key) < 32:
            raise RuntimeError(
                f"SECRET_KEY must be at least 32 characters in {self.ENVIRONMENT}."
            )
        return key

    def validate_for_app_startup(self) -> None:
        self.require_secret_key()


settings = Settings()
