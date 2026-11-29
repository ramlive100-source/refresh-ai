import json
import uuid

from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.core.logging import request_id_ctx


class RequestContextMiddleware:
    """Pure ASGI middleware attaching X-Request-Id, security headers, and body size enforcement."""

    def __init__(self, app: ASGIApp, *, max_request_bytes: int) -> None:
        self.app = app
        self._max_request_bytes = max_request_bytes

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        headers = {k.decode("latin1").lower(): v.decode("latin1") for k, v in scope.get("headers", [])}
        req_id = headers.get("x-request-id") or f"req_{uuid.uuid4().hex[:16]}"
        token = request_id_ctx.set(req_id)

        content_length = headers.get("content-length")
        if content_length:
            try:
                if int(content_length) > self._max_request_bytes:
                    await self._send_too_large(send, req_id)
                    request_id_ctx.reset(token)
                    return
            except ValueError:
                pass

        received_bytes = 0

        async def guarded_receive() -> Message:
            nonlocal received_bytes
            message = await receive()
            if message["type"] == "http.request":
                body = message.get("body", b"")
                received_bytes += len(body)
                if received_bytes > self._max_request_bytes:
                    raise _PayloadTooLargeSignal()
            return message

        async def send_with_headers(message: Message) -> None:
            if message["type"] == "http.response.start":
                raw_headers = list(message.get("headers", []))
                extra = [
                    (b"x-request-id", req_id.encode("latin1")),
                    (b"x-content-type-options", b"nosniff"),
                    (b"x-frame-options", b"DENY"),
                    (b"referrer-policy", b"strict-origin-when-cross-origin"),
                ]
                if headers.get("x-forwarded-proto", "").lower() == "https":
                    extra.append((b"strict-transport-security", b"max-age=31536000; includeSubDomains"))
                existing_keys = {k.lower() for k, _ in raw_headers}
                for key, val in extra:
                    if key not in existing_keys:
                        raw_headers.append((key, val))
                message = {**message, "headers": raw_headers}
            await send(message)

        try:
            await self.app(scope, guarded_receive, send_with_headers)
        except _PayloadTooLargeSignal:
            await self._send_too_large(send, req_id)
        finally:
            request_id_ctx.reset(token)

    @staticmethod
    async def _send_too_large(send: Send, req_id: str) -> None:
        payload = json.dumps(
            {
                "error": {
                    "code": "payload_too_large",
                    "message": "Request body exceeds maximum allowed size.",
                    "request_id": req_id,
                    "details": {},
                }
            }
        ).encode("utf-8")
        await send(
            {
                "type": "http.response.start",
                "status": 413,
                "headers": [
                    (b"content-type", b"application/json"),
                    (b"content-length", str(len(payload)).encode("latin1")),
                    (b"x-request-id", req_id.encode("latin1")),
                ],
            }
        )
        await send({"type": "http.response.body", "body": payload})


class _PayloadTooLargeSignal(Exception):
    pass
