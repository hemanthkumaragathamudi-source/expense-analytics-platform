from datetime import datetime, timezone
import json
import logging
import sys
from typing import Any, Dict


class JsonLogFormatter(logging.Formatter):
    """Formats operational log records as single-line structured JSON."""

    def format(self, record: logging.LogRecord) -> str:
        payload: Dict[str, Any] = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }

        for key in ("request_id", "method", "path", "status_code", "duration_ms", "environment"):
            value = getattr(record, key, None)
            if value is not None:
                payload[key] = value

        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)

        return json.dumps(payload, default=str)


def configure_logging(level: str = "INFO") -> logging.Logger:
    """Configure root JSON logging cleanly without adding duplicate handlers."""
    app_logger = logging.getLogger("etracker")
    app_logger.setLevel(getattr(logging, level.upper(), logging.INFO))

    if not any(isinstance(getattr(h, "formatter", None), JsonLogFormatter) for h in app_logger.handlers):
        handler = logging.StreamHandler(sys.stdout)
        handler.setFormatter(JsonLogFormatter())
        app_logger.addHandler(handler)

    app_logger.propagate = False
    return app_logger
