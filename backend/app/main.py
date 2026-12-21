from contextlib import asynccontextmanager
import time
import uuid

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.api.endpoints import (
    auth,
    budgets,
    categories,
    dashboard,
    exchange_rates,
    health,
    historical_import,
    payment_methods,
    transactions,
)
from app.core.config import settings
from app.core.logging_config import configure_logging
from app.core.rate_limit import SlidingWindowRateLimiter

app_logger = configure_logging(settings.LOG_LEVEL)
AUTH_RATE_LIMITED_PATHS = {"/api/auth/login", "/api/auth/register"}
WRITE_HEAVY_RATE_LIMITED_PATHS = {
    "/api/historical-data/import",
    "/api/exchange-rates/sync",
}


@asynccontextmanager
async def lifespan(app: FastAPI):
    settings.validate_for_app_startup()
    app_logger.info(
        "Backend application starting",
        extra={"environment": settings.ENVIRONMENT},
    )
    yield


def create_app() -> FastAPI:
    application = FastAPI(
        title=settings.PROJECT_NAME,
        lifespan=lifespan,
        docs_url="/docs" if settings.docs_enabled else None,
        redoc_url="/redoc" if settings.docs_enabled else None,
        openapi_url="/openapi.json" if settings.docs_enabled else None,
    )
    rate_limiter = SlidingWindowRateLimiter()
    application.state.rate_limiter = rate_limiter

    @application.middleware("http")
    async def rate_limit_middleware(request: Request, call_next):
        if settings.RATE_LIMIT_ENABLED and request.method == "POST":
            path = request.url.path.rstrip("/") or "/"
            bucket_limit = None
            if path in AUTH_RATE_LIMITED_PATHS:
                bucket_limit = ("auth", settings.AUTH_RATE_LIMIT_PER_WINDOW)
            elif path in WRITE_HEAVY_RATE_LIMITED_PATHS:
                bucket_limit = ("write_heavy", settings.WRITE_HEAVY_RATE_LIMIT_PER_WINDOW)

            if bucket_limit is not None:
                bucket_name, limit = bucket_limit
                client_ip = request.client.host if request.client else "unknown"
                allowed, retry_after = rate_limiter.check_and_record(
                    bucket_name=bucket_name,
                    client_key=client_ip,
                    limit=limit,
                    window_seconds=settings.RATE_LIMIT_WINDOW_SECONDS,
                )
                if not allowed:
                    return JSONResponse(
                        status_code=429,
                        content={"detail": "Too many requests. Please try again later."},
                        headers={"Retry-After": str(retry_after)},
                    )

        return await call_next(request)

    if settings.cors_origins:
        application.add_middleware(
            CORSMiddleware,
            allow_origins=settings.cors_origins,
            allow_credentials=settings.cors_allow_credentials,
            allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
            allow_headers=["Authorization", "Content-Type", "X-Request-ID"],
        )

    @application.middleware("http")
    async def request_logging_middleware(request: Request, call_next):
        request_id = request.headers.get("X-Request-ID") or str(uuid.uuid4())
        start = time.perf_counter()
        try:
            response = await call_next(request)
        except Exception:
            duration_ms = round((time.perf_counter() - start) * 1000, 2)
            app_logger.exception(
                "Unhandled request error",
                extra={
                    "request_id": request_id,
                    "method": request.method,
                    "path": request.url.path,
                    "status_code": 500,
                    "duration_ms": duration_ms,
                    "environment": settings.ENVIRONMENT,
                },
            )
            raise

        duration_ms = round((time.perf_counter() - start) * 1000, 2)
        response.headers["X-Request-ID"] = request_id
        app_logger.info(
            "Request completed",
            extra={
                "request_id": request_id,
                "method": request.method,
                "path": request.url.path,
                "status_code": response.status_code,
                "duration_ms": duration_ms,
                "environment": settings.ENVIRONMENT,
            },
        )
        return response

    application.include_router(health.router, prefix="/api", tags=["Health"])
    application.include_router(auth.router, prefix="/api/auth", tags=["Auth"])
    application.include_router(categories.router, prefix="/api/categories", tags=["Categories"])
    application.include_router(payment_methods.router, prefix="/api/payment-methods", tags=["Payment Methods"])
    application.include_router(transactions.router, prefix="/api/transactions", tags=["Transactions"])
    application.include_router(budgets.router, prefix="/api/budgets", tags=["Budgets"])
    application.include_router(dashboard.router, prefix="/api/dashboard", tags=["Dashboard"])
    application.include_router(historical_import.router, prefix="/api/historical-data", tags=["Historical Data"])
    application.include_router(exchange_rates.router, prefix="/api/exchange-rates", tags=["Exchange Rates"])
    return application


app = create_app()
