from typing import Any


class AppException(Exception):
    """Base application exception rendered into a uniform JSON error envelope."""

    def __init__(
        self,
        *,
        status_code: int,
        code: str,
        message: str,
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message
        self.details = details or {}


class UnauthorizedError(AppException):
    def __init__(self, message: str = "Authentication required.", code: str = "unauthorized") -> None:
        super().__init__(status_code=401, code=code, message=message)


class ForbiddenError(AppException):
    def __init__(self, message: str = "Access denied.", code: str = "forbidden") -> None:
        super().__init__(status_code=403, code=code, message=message)


class NotFoundError(AppException):
    def __init__(self, message: str = "Resource not found.", code: str = "not_found") -> None:
        super().__init__(status_code=404, code=code, message=message)


class ConflictError(AppException):
    def __init__(self, message: str = "Resource conflict.", code: str = "conflict") -> None:
        super().__init__(status_code=409, code=code, message=message)


class ValidationAppError(AppException):
    def __init__(
        self,
        message: str = "Invalid request.",
        code: str = "validation_error",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(status_code=422, code=code, message=message, details=details)


class PayloadTooLargeError(AppException):
    def __init__(self, message: str = "Request body exceeds maximum allowed size.") -> None:
        super().__init__(status_code=413, code="payload_too_large", message=message)


class RateLimitedError(AppException):
    def __init__(self, message: str = "Rate limit exceeded. Please wait briefly before retrying.") -> None:
        super().__init__(status_code=429, code="rate_limited", message=message)


class ServiceUnavailableError(AppException):
    def __init__(self, message: str = "Service temporarily unavailable.", code: str = "service_unavailable") -> None:
        super().__init__(status_code=503, code=code, message=message)


class DeviceNotRegisteredError(AppException):
    def __init__(
        self,
        message: str = "This device is not registered with REFRESH AI. Enroll your device to continue.",
    ) -> None:
        super().__init__(status_code=403, code="DEVICE_NOT_REGISTERED", message=message)


class DeviceRevokedError(AppException):
    def __init__(
        self,
        message: str = "This device no longer has access to REFRESH AI. Contact the administrator for help.",
    ) -> None:
        super().__init__(status_code=403, code="DEVICE_REVOKED", message=message)


class DeviceLimitReachedError(AppException):
    def __init__(
        self,
        max_devices: int = 20,
    ) -> None:
        super().__init__(
            status_code=403,
            code="DEVICE_LIMIT_REACHED",
            message=(
                f"REFRESH AI has reached its limit of {max_devices} registered devices. "
                "Contact the administrator if you need this device to be approved."
            ),
            details={"max_registered_devices": max_devices},
        )


class AIQuotaExceededError(AppException):
    def __init__(
        self,
        message: str = "REFRESH AI has reached its current free AI usage limit. Please try again later.",
        *,
        retry_after_seconds: int = 60,
    ) -> None:
        super().__init__(
            status_code=429,
            code="AI_QUOTA_EXCEEDED",
            message=message,
            details={"retryable": True, "retry_after_seconds": retry_after_seconds},
        )


class DatabaseUnavailableError(AppException):
    def __init__(
        self,
        message: str = "REFRESH AI is temporarily unable to access saved conversations. Your message has not been marked as completed.",
    ) -> None:
        super().__init__(status_code=503, code="DATABASE_UNAVAILABLE", message=message)

