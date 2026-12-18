from __future__ import annotations

from contextlib import asynccontextmanager
import html
import logging
import re
import time
from typing import Literal, Optional
from urllib.parse import quote
from fastapi import BackgroundTasks, FastAPI, Header, HTTPException, Query, Request, status
from fastapi.responses import HTMLResponse, JSONResponse
from pydantic import BaseModel, Field

from .config import settings
from .database import db_transaction, get_connection, init_db
from .email_service import send_password_reset_email
from .security import (
    SlidingWindowRateLimiter,
    create_access_token,
    generate_secure_token,
    hash_password,
    hash_token,
    is_valid_email,
    normalize_email,
    validate_password_policy,
    verify_access_token,
    verify_password,
)


class TokenRedactingFilter(logging.Filter):
    _pattern = re.compile(r"(token=)[^&\s\"']+", re.IGNORECASE)

    def filter(self, record: logging.LogRecord) -> bool:
        if isinstance(record.msg, str):
            record.msg = self._pattern.sub(r"\1[REDACTED]", record.msg)
        if record.args:
            redacted = []
            for arg in record.args if isinstance(record.args, tuple) else (record.args,):
                if isinstance(arg, str):
                    redacted.append(self._pattern.sub(r"\1[REDACTED]", arg))
                else:
                    redacted.append(arg)
            record.args = tuple(redacted)
        return True


logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
for logger_name in ("uvicorn.access", "rental_tracker.auth", "rental_tracker.email"):
    logging.getLogger(logger_name).addFilter(TokenRedactingFilter())

logger = logging.getLogger("rental_tracker.auth")
rate_limiter = SlidingWindowRateLimiter()


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    yield


app = FastAPI(title="Rental Property & Lease Tracker Auth API", version="1.1.0", lifespan=lifespan)


class AuthCredentialsRequest(BaseModel):
    email: str = Field(..., min_length=3, max_length=254)
    password: str = Field(..., min_length=1, max_length=256)


class RefreshRequest(BaseModel):
    refreshToken: str = Field(..., min_length=16, max_length=512)


class LogoutRequest(BaseModel):
    refreshToken: Optional[str] = Field(default=None, max_length=512)


class ForgotPasswordRequest(BaseModel):
    email: str = Field(..., min_length=3, max_length=254)


class ResetPasswordRequest(BaseModel):
    token: str = Field(..., min_length=16, max_length=512)
    newPassword: str = Field(..., min_length=1, max_length=256)


class FirebaseProfileSyncRequest(BaseModel):
    firebaseUid: str = Field(..., min_length=4, max_length=128)
    fullName: str = Field(default="", max_length=160)
    email: str = Field(default="", max_length=254)
    authProvider: Literal["google", "apple", "password"]
    profileImageUrl: Optional[str] = Field(default=None, max_length=1024)
    createdAt: Optional[int] = Field(default=None, ge=0)


def _client_ip(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for")
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.client.host if request.client else "unknown"


def _enforce_rate_limit(bucket_key: str, max_requests: int, window_seconds: int) -> None:
    allowed, retry_after = rate_limiter.allow(bucket_key, max_requests, window_seconds)
    if not allowed:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=f"Too many requests. Please try again in {retry_after} seconds.",
            headers={"Retry-After": str(retry_after)},
        )


def _issue_session_tokens(conn, *, user_id: int, email: str, token_version: int) -> dict:
    now = int(time.time())
    access_token = create_access_token(
        user_id=user_id,
        email=email,
        token_version=token_version,
        secret_key=settings.secret_key,
        expires_minutes=settings.access_token_expire_minutes,
    )
    raw_refresh = generate_secure_token()
    refresh_hash = hash_token(raw_refresh, settings.secret_key)
    refresh_expires_at = now + (settings.refresh_token_expire_days * 86400)

    conn.execute(
        """
        INSERT INTO refresh_tokens (user_id, token_hash, expires_at, created_at)
        VALUES (?, ?, ?, ?)
        """,
        (user_id, refresh_hash, refresh_expires_at, now),
    )

    return {
        "accessToken": access_token,
        "refreshToken": raw_refresh,
        "user": {
            "id": user_id,
            "email": email,
        },
    }


def _serialize_profile(row) -> dict:
    return {
        "id": int(row["id"]),
        "firebaseUid": row["firebase_uid"],
        "fullName": row["full_name"],
        "email": row["email"],
        "authProvider": row["auth_provider"],
        "profileImageUrl": row["profile_image_url"],
        "createdAt": int(row["created_at"]),
        "updatedAt": int(row["updated_at"]),
    }


@app.get("/health")
def health_check():
    return {
        "status": "ok",
        "smtpConfigured": settings.is_smtp_configured,
    }


@app.post("/api/users/firebase-sync")
def sync_firebase_profile(payload: FirebaseProfileSyncRequest):
    uid = payload.firebaseUid.strip()
    if not uid:
        raise HTTPException(status_code=400, detail="Firebase UID is required.")

    cleaned_name = payload.fullName.strip()
    cleaned_email = normalize_email(payload.email) if payload.email.strip() else ""
    if cleaned_email and not is_valid_email(cleaned_email):
        raise HTTPException(status_code=400, detail="Please enter a valid email address.")

    now = int(time.time())
    account_created_at = int(payload.createdAt) if payload.createdAt else now

    with db_transaction() as conn:
        existing = conn.execute(
            "SELECT * FROM users WHERE firebase_uid = ?",
            (uid,),
        ).fetchone()

        if not existing and cleaned_email:
            existing = conn.execute(
                "SELECT * FROM users WHERE email = ?",
                (cleaned_email,),
            ).fetchone()

        if existing:
            resolved_name = cleaned_name or existing["full_name"]
            resolved_email = cleaned_email or existing["email"]
            resolved_image = payload.profileImageUrl if payload.profileImageUrl else existing["profile_image_url"]
            resolved_created_at = min(int(existing["created_at"]), account_created_at) if payload.createdAt else int(existing["created_at"])

            conn.execute(
                """
                UPDATE users
                SET firebase_uid = ?,
                    full_name = ?,
                    email = ?,
                    auth_provider = ?,
                    profile_image_url = ?,
                    created_at = ?,
                    updated_at = ?
                WHERE id = ?
                """,
                (
                    uid,
                    resolved_name,
                    resolved_email,
                    payload.authProvider,
                    resolved_image,
                    resolved_created_at,
                    now,
                    existing["id"],
                ),
            )
            updated = conn.execute("SELECT * FROM users WHERE id = ?", (existing["id"],)).fetchone()
            logger.info("Synchronized existing user profile id=%s provider=%s", existing["id"], payload.authProvider)
            return _serialize_profile(updated)

        fallback_email = cleaned_email or f"{uid}@privaterelay.appleid.local"
        cursor = conn.execute(
            """
            INSERT INTO users (
                firebase_uid, full_name, email, password_hash,
                auth_provider, profile_image_url, token_version, created_at, updated_at
            )
            VALUES (?, ?, ?, '', ?, ?, 1, ?, ?)
            """,
            (
                uid,
                cleaned_name,
                fallback_email,
                payload.authProvider,
                payload.profileImageUrl,
                account_created_at,
                now,
            ),
        )
        created = conn.execute("SELECT * FROM users WHERE id = ?", (int(cursor.lastrowid),)).fetchone()
        logger.info("Created user profile id=%s provider=%s", created["id"], payload.authProvider)
        return _serialize_profile(created)


@app.get("/api/users/profile/{firebase_uid}")
def get_firebase_profile(firebase_uid: str):
    conn = get_connection()
    try:
        row = conn.execute("SELECT * FROM users WHERE firebase_uid = ?", (firebase_uid.strip(),)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="User profile not found.")
        return _serialize_profile(row)
    finally:
        conn.close()


@app.post("/api/auth/register", status_code=status.HTTP_201_CREATED)
def register(payload: AuthCredentialsRequest, request: Request):
    ip = _client_ip(request)
    _enforce_rate_limit(f"register:{ip}", max_requests=10, window_seconds=900)

    if not is_valid_email(payload.email):
        raise HTTPException(status_code=400, detail="Please enter a valid email address.")

    valid_pw, pw_error = validate_password_policy(payload.password)
    if not valid_pw:
        raise HTTPException(status_code=400, detail=pw_error)

    email = normalize_email(payload.email)
    pw_hash = hash_password(payload.password)
    now = int(time.time())

    with db_transaction() as conn:
        existing = conn.execute("SELECT id FROM users WHERE email = ?", (email,)).fetchone()
        if existing:
            raise HTTPException(status_code=409, detail="An account with this email already exists.")

        cursor = conn.execute(
            """
            INSERT INTO users (email, password_hash, token_version, created_at, updated_at)
            VALUES (?, ?, 1, ?, ?)
            """,
            (email, pw_hash, now, now),
        )
        user_id = int(cursor.lastrowid)
        session = _issue_session_tokens(conn, user_id=user_id, email=email, token_version=1)

    logger.info("Registered new user id=%s", user_id)
    return session


@app.post("/api/auth/login")
def login(payload: AuthCredentialsRequest, request: Request):
    ip = _client_ip(request)
    email = normalize_email(payload.email)
    _enforce_rate_limit(f"login:{ip}:{email}", max_requests=10, window_seconds=900)

    if not is_valid_email(email):
        raise HTTPException(status_code=400, detail="Please enter a valid email address.")

    with db_transaction() as conn:
        user = conn.execute(
            "SELECT id, email, password_hash, token_version FROM users WHERE email = ?",
            (email,),
        ).fetchone()
        if not user or not verify_password(user["password_hash"], payload.password):
            raise HTTPException(status_code=401, detail="Incorrect email or password.")

        session = _issue_session_tokens(
            conn,
            user_id=int(user["id"]),
            email=user["email"],
            token_version=int(user["token_version"]),
        )

    logger.info("User login succeeded id=%s", user["id"])
    return session


@app.post("/api/auth/refresh")
def refresh_session(payload: RefreshRequest):
    token_digest = hash_token(payload.refreshToken, settings.secret_key)
    now = int(time.time())

    with db_transaction() as conn:
        row = conn.execute(
            """
            SELECT rt.id, rt.user_id, rt.expires_at, rt.revoked_at, u.email, u.token_version
            FROM refresh_tokens rt
            JOIN users u ON u.id = rt.user_id
            WHERE rt.token_hash = ?
            """,
            (token_digest,),
        ).fetchone()

        if not row or row["revoked_at"] is not None or int(row["expires_at"]) <= now:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Your session has expired or was invalidated. Please sign in again.",
            )

        conn.execute(
            "UPDATE refresh_tokens SET revoked_at = ? WHERE id = ?",
            (now, row["id"]),
        )
        session = _issue_session_tokens(
            conn,
            user_id=int(row["user_id"]),
            email=row["email"],
            token_version=int(row["token_version"]),
        )

    return session


@app.post("/api/auth/logout")
def logout(payload: LogoutRequest):
    if payload.refreshToken:
        token_digest = hash_token(payload.refreshToken, settings.secret_key)
        now = int(time.time())
        with db_transaction() as conn:
            conn.execute(
                "UPDATE refresh_tokens SET revoked_at = ? WHERE token_hash = ? AND revoked_at IS NULL",
                (now, token_digest),
            )
    return {"message": "Signed out."}


@app.get("/api/auth/me")
def current_user(authorization: Optional[str] = Header(default=None)):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing authentication token.")
    raw_jwt = authorization.removeprefix("Bearer ").strip()
    claims = verify_access_token(raw_jwt, settings.secret_key)
    if not claims:
        raise HTTPException(status_code=401, detail="Invalid or expired authentication token.")

    conn = get_connection()
    try:
        user = conn.execute(
            "SELECT id, email, token_version FROM users WHERE id = ?",
            (int(claims["sub"]),),
        ).fetchone()
        if not user or int(user["token_version"]) != int(claims.get("ver", -1)):
            raise HTTPException(status_code=401, detail="Session has been invalidated.")
        return {"id": int(user["id"]), "email": user["email"]}
    finally:
        conn.close()


@app.post("/api/auth/forgot-password")
def forgot_password(payload: ForgotPasswordRequest, request: Request, background_tasks: BackgroundTasks):
    ip = _client_ip(request)
    if not is_valid_email(payload.email):
        raise HTTPException(status_code=400, detail="Please enter a valid email address.")

    email = normalize_email(payload.email)
    _enforce_rate_limit(f"forgot:ip:{ip}", max_requests=10, window_seconds=900)
    _enforce_rate_limit(f"forgot:email:{email}", max_requests=5, window_seconds=900)

    generic_response = {
        "message": "Password reset instructions have been sent to your registered email address. Please check your inbox."
    }

    now = int(time.time())
    expires_at = now + (settings.reset_token_expire_minutes * 60)
    raw_token: str | None = None
    recipient_email: str | None = None

    with db_transaction() as conn:
        user = conn.execute("SELECT id, email FROM users WHERE email = ?", (email,)).fetchone()
        if user:
            conn.execute(
                """
                UPDATE password_reset_tokens
                SET used_at = ?
                WHERE user_id = ? AND used_at IS NULL
                """,
                (now, user["id"]),
            )
            raw_token = generate_secure_token()
            token_digest = hash_token(raw_token, settings.secret_key)
            conn.execute(
                """
                INSERT INTO password_reset_tokens (user_id, token_hash, expires_at, created_at)
                VALUES (?, ?, ?, ?)
                """,
                (user["id"], token_digest, expires_at, now),
            )
            recipient_email = user["email"]
            logger.info("Created password reset token for user id=%s", user["id"])

    if raw_token and recipient_email:
        background_tasks.add_task(_safe_send_reset_email, recipient_email, raw_token)

    return generic_response


def _safe_send_reset_email(recipient_email: str, raw_token: str) -> None:
    try:
        send_password_reset_email(recipient_email, raw_token, settings)
    except Exception:
        logger.error("Background password reset email dispatch failed.")


@app.get("/api/auth/reset-password/verify")
def verify_reset_token(token: str = Query(..., min_length=16, max_length=512)):
    token_digest = hash_token(token.strip(), settings.secret_key)
    now = int(time.time())

    conn = get_connection()
    try:
        row = conn.execute(
            """
            SELECT id, expires_at, used_at
            FROM password_reset_tokens
            WHERE token_hash = ?
            """,
            (token_digest,),
        ).fetchone()
    finally:
        conn.close()

    if not row:
        raise HTTPException(status_code=400, detail="This password reset link is invalid.")
    if row["used_at"] is not None:
        raise HTTPException(status_code=400, detail="This password reset link has already been used.")
    if int(row["expires_at"]) <= now:
        raise HTTPException(status_code=400, detail="This password reset link has expired. Please request a new one.")

    return {"valid": True}


@app.post("/api/auth/reset-password")
def reset_password(payload: ResetPasswordRequest, request: Request):
    ip = _client_ip(request)
    _enforce_rate_limit(f"reset:{ip}", max_requests=10, window_seconds=900)

    raw_token = payload.token.strip()
    if not raw_token:
        raise HTTPException(status_code=400, detail="Reset token is required.")

    valid_pw, pw_error = validate_password_policy(payload.newPassword)
    if not valid_pw:
        raise HTTPException(status_code=400, detail=pw_error)

    token_digest = hash_token(raw_token, settings.secret_key)
    new_pw_hash = hash_password(payload.newPassword)
    now = int(time.time())

    with db_transaction() as conn:
        row = conn.execute(
            """
            SELECT id, user_id, expires_at, used_at
            FROM password_reset_tokens
            WHERE token_hash = ?
            """,
            (token_digest,),
        ).fetchone()

        if not row:
            raise HTTPException(status_code=400, detail="This password reset link is invalid.")
        if row["used_at"] is not None:
            raise HTTPException(status_code=400, detail="This password reset link has already been used.")
        if int(row["expires_at"]) <= now:
            raise HTTPException(status_code=400, detail="This password reset link has expired. Please request a new one.")

        user_id = int(row["user_id"])

        conn.execute(
            """
            UPDATE users
            SET password_hash = ?, token_version = token_version + 1, updated_at = ?
            WHERE id = ?
            """,
            (new_pw_hash, now, user_id),
        )

        conn.execute(
            """
            UPDATE password_reset_tokens
            SET used_at = ?
            WHERE user_id = ? AND used_at IS NULL
            """,
            (now, user_id),
        )

        conn.execute(
            """
            UPDATE refresh_tokens
            SET revoked_at = ?
            WHERE user_id = ? AND revoked_at IS NULL
            """,
            (now, user_id),
        )

    logger.info("Password reset completed for user id=%s", user_id)
    return {"message": "Your password has been successfully reset!"}


@app.get("/.well-known/apple-app-site-association")
def apple_app_site_association():
    app_id = f"{settings.apple_team_id}.{settings.ios_bundle_id}"
    return JSONResponse(
        content={
            "applinks": {
                "apps": [],
                "details": [
                    {
                        "appIDs": [app_id],
                        "components": [
                            {"/": "/reset-password", "comment": "Password reset link"},
                            {"/": "/reset-password/*", "comment": "Password reset link"},
                        ],
                    }
                ],
            }
        }
    )


@app.get("/reset-password", response_class=HTMLResponse)
def reset_password_landing(token: str = Query(default="", max_length=512)):
    safe_token = token.strip()
    deep_link = f"{settings.ios_url_scheme}://reset-password?token={quote(safe_token, safe='')}"
    escaped_deep_link = html.escape(deep_link, quote=True)
    js_deep_link = deep_link.replace("\\", "\\\\").replace('"', '\\"')

    body = f"""\
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Open Lease Tracker</title>
  <style>
    body {{
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 24px;
      background: linear-gradient(135deg, #29218C, #4F45E6, #0FB3A8);
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;
      color: #1C1E26;
    }}
    .card {{
      width: 100%;
      max-width: 420px;
      background: #FFFFFF;
      border-radius: 20px;
      padding: 28px 24px;
      box-shadow: 0 14px 40px rgba(0, 0, 0, 0.20);
      text-align: center;
    }}
    h1 {{
      margin: 0 0 10px;
      font-size: 22px;
    }}
    p {{
      margin: 0 0 22px;
      color: #5C6270;
      font-size: 15px;
      line-height: 1.5;
    }}
    .btn {{
      display: block;
      padding: 15px 20px;
      border-radius: 14px;
      background: linear-gradient(135deg, #4F45E6, #0FB3A8);
      color: #FFFFFF;
      text-decoration: none;
      font-weight: 700;
      font-size: 16px;
    }}
  </style>
</head>
<body>
  <div class="card">
    <h1>Reset Your Password</h1>
    <p>Tap below to open the Rental Property &amp; Lease Tracker app and create a new password.</p>
    <a class="btn" href="{escaped_deep_link}">Open Lease Tracker</a>
  </div>
  <script>
    window.location.href = "{js_deep_link}";
  </script>
</body>
</html>
"""
    return HTMLResponse(content=body)
