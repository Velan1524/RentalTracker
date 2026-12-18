import os
from pathlib import Path
import time
from fastapi.testclient import TestClient

from app.config import Settings, settings
from app.database import get_connection, init_db
from app.email_service import build_password_reset_email
from app.main import app, rate_limiter
from app.security import hash_token


def _setup_isolated_db(tmp_path: Path, monkeypatch) -> str:
    db_file = str(tmp_path / "test_rental_tracker.db")
    test_settings = Settings(
        secret_key="test-secret-key-for-unit-tests-only-32bytes",
        database_path=db_file,
        public_base_url="https://auth.example.com",
        apple_team_id="ABC1234567",
        ios_bundle_id="com.company.leaseTracker",
        ios_url_scheme="rentaltracker",
        gmail_username="sender@gmail.com",
        gmail_app_password="abcd-efgh-ijkl-mnop",
        email_from_address="sender@gmail.com",
    )
    monkeypatch.setattr("app.config.settings", test_settings)
    monkeypatch.setattr("app.database.settings", test_settings)
    monkeypatch.setattr("app.main.settings", test_settings)
    monkeypatch.setattr("app.email_service.settings", test_settings)
    rate_limiter.reset()
    init_db(db_file)
    return db_file


def test_end_to_end_password_reset_and_session_invalidation(tmp_path, monkeypatch):
    db_file = _setup_isolated_db(tmp_path, monkeypatch)

    captured_emails = []

    def fake_send(recipient_email: str, raw_token: str, cfg=None):
        captured_emails.append((recipient_email, raw_token, build_password_reset_email(recipient_email, raw_token, cfg)))

    monkeypatch.setattr("app.main.send_password_reset_email", fake_send)

    with TestClient(app) as client:
        reg_resp = client.post(
            "/api/auth/register",
            json={"email": "Owner@Gmail.com", "password": "OldPassword1!"},
        )
        assert reg_resp.status_code == 201
        reg_data = reg_resp.json()
        old_access = reg_data["accessToken"]
        old_refresh = reg_data["refreshToken"]

        conn = get_connection(db_file)
        user_row = conn.execute("SELECT id, email, password_hash FROM users WHERE email = ?", ("owner@gmail.com",)).fetchone()
        conn.close()
        assert user_row is not None
        assert user_row["password_hash"].startswith("$argon2id$")

        fp_resp = client.post("/api/auth/forgot-password", json={"email": "owner@gmail.com"})
        assert fp_resp.status_code == 200
        assert fp_resp.json()["message"] == (
            "Password reset instructions have been sent to your registered email address. Please check your inbox."
        )
        assert len(captured_emails) == 1
        recipient, raw_token, email_msg = captured_emails[0]
        assert recipient == "owner@gmail.com"
        assert email_msg["Subject"] == "Reset Your Rental Property Tracker Password"

        reset_resp = client.post(
            "/api/auth/reset-password",
            json={"token": raw_token, "newPassword": "NewSecurePassword1!"},
        )
        assert reset_resp.status_code == 200
        assert reset_resp.json()["message"] == "Your password has been successfully reset!"

        reuse_resp = client.post(
            "/api/auth/reset-password",
            json={"token": raw_token, "newPassword": "AnotherPassword1!"},
        )
        assert reuse_resp.status_code == 400

        refresh_old = client.post("/api/auth/refresh", json={"refreshToken": old_refresh})
        assert refresh_old.status_code == 401
        me_old = client.get("/api/auth/me", headers={"Authorization": f"Bearer {old_access}"})
        assert me_old.status_code == 401

        new_login = client.post(
            "/api/auth/login",
            json={"email": "owner@gmail.com", "password": "NewSecurePassword1!"},
        )
        assert new_login.status_code == 200


def test_firebase_profile_sync_prevents_duplicates(tmp_path, monkeypatch):
    db_file = _setup_isolated_db(tmp_path, monkeypatch)

    with TestClient(app) as client:
        # 1. First Apple sign-in includes full name & private relay email
        first = client.post(
            "/api/users/firebase-sync",
            json={
                "firebaseUid": "firebase_apple_uid_001",
                "fullName": "Alex Morgan",
                "email": "alex@privaterelay.appleid.com",
                "authProvider": "apple",
                "profileImageUrl": None,
                "createdAt": 1700000000,
            },
        )
        assert first.status_code == 200
        first_data = first.json()
        assert first_data["firebaseUid"] == "firebase_apple_uid_001"
        assert first_data["fullName"] == "Alex Morgan"
        assert first_data["createdAt"] == 1700000000

        # 2. Subsequent Apple sign-in omits fullName; existing profile & name are preserved without duplicates
        second = client.post(
            "/api/users/firebase-sync",
            json={
                "firebaseUid": "firebase_apple_uid_001",
                "fullName": "",
                "email": "alex@privaterelay.appleid.com",
                "authProvider": "apple",
                "profileImageUrl": None,
                "createdAt": 1700000000,
            },
        )
        assert second.status_code == 200
        second_data = second.json()
        assert second_data["id"] == first_data["id"]
        assert second_data["fullName"] == "Alex Morgan"
        assert second_data["createdAt"] == 1700000000

        # 3. Existing local email user linked to Firebase UID without creating duplicate
        client.post(
            "/api/auth/register",
            json={"email": "landlord@gmail.com", "password": "StrongPassword1!"},
        )
        linked = client.post(
            "/api/users/firebase-sync",
            json={
                "firebaseUid": "firebase_google_uid_002",
                "fullName": "Landlord User",
                "email": "Landlord@Gmail.com",
                "authProvider": "google",
                "profileImageUrl": "https://lh3.googleusercontent.com/avatar.png",
                "createdAt": 1710000000,
            },
        )
        assert linked.status_code == 200
        assert linked.json()["firebaseUid"] == "firebase_google_uid_002"

        conn = get_connection(db_file)
        total_rows = conn.execute("SELECT COUNT(*) AS cnt FROM users").fetchone()["cnt"]
        conn.close()
        assert total_rows == 2


def test_expired_reset_token_rejected(tmp_path, monkeypatch):
    db_file = _setup_isolated_db(tmp_path, monkeypatch)
    captured = []
    monkeypatch.setattr("app.main.send_password_reset_email", lambda r, t, c=None: captured.append(t))

    with TestClient(app) as client:
        client.post("/api/auth/register", json={"email": "user@gmail.com", "password": "ValidPassword1!"})
        client.post("/api/auth/forgot-password", json={"email": "user@gmail.com"})
        raw_token = captured[0]

        conn = get_connection(db_file)
        conn.execute("UPDATE password_reset_tokens SET expires_at = ?", (int(time.time()) - 60,))
        conn.commit()
        conn.close()

        verify_resp = client.get("/api/auth/reset-password/verify", params={"token": raw_token})
        assert verify_resp.status_code == 400


def test_rate_limiting_and_universal_link_endpoints(tmp_path, monkeypatch):
    _setup_isolated_db(tmp_path, monkeypatch)
    monkeypatch.setattr("app.main.send_password_reset_email", lambda r, t, c=None: None)

    with TestClient(app) as client:
        for _ in range(5):
            r = client.post("/api/auth/forgot-password", json={"email": "ratelimit@gmail.com"})
            assert r.status_code == 200

        blocked = client.post("/api/auth/forgot-password", json={"email": "ratelimit@gmail.com"})
        assert blocked.status_code == 429

        aasa = client.get("/.well-known/apple-app-site-association")
        assert aasa.status_code == 200
        details = aasa.json()["applinks"]["details"]
        assert details[0]["appIDs"] == ["ABC1234567.com.company.leaseTracker"]
