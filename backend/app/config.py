from dataclasses import dataclass
import os
from pathlib import Path
from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")


@dataclass(frozen=True)
class Settings:
    app_name: str = os.getenv("APP_NAME", "Rental Property & Lease Tracker")
    host: str = os.getenv("HOST", "0.0.0.0")
    port: int = int(os.getenv("PORT", "8000"))
    public_base_url: str = os.getenv("PUBLIC_BASE_URL", "http://127.0.0.1:8000").rstrip("/")

    secret_key: str = os.getenv("SECRET_KEY", "dev-only-insecure-secret-change-in-production")
    access_token_expire_minutes: int = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "15"))
    refresh_token_expire_days: int = int(os.getenv("REFRESH_TOKEN_EXPIRE_DAYS", "30"))
    reset_token_expire_minutes: int = max(15, min(30, int(os.getenv("RESET_TOKEN_EXPIRE_MINUTES", "20"))))

    apple_team_id: str = os.getenv("APPLE_TEAM_ID", "TEAM_ID_HERE")
    ios_bundle_id: str = os.getenv("IOS_BUNDLE_ID", "com.velanm.RentalTracker")
    ios_url_scheme: str = os.getenv("IOS_URL_SCHEME", "rentaltracker")

    database_path: str = os.getenv("DATABASE_PATH", str(BASE_DIR / "rental_tracker.db"))

    gmail_smtp_host: str = os.getenv("GMAIL_SMTP_HOST", "smtp.gmail.com")
    gmail_smtp_port: int = int(os.getenv("GMAIL_SMTP_PORT", "587"))
    gmail_username: str = os.getenv("GMAIL_USERNAME", "")
    gmail_app_password: str = os.getenv("GMAIL_APP_PASSWORD", "")
    email_from_name: str = os.getenv("EMAIL_FROM_NAME", "Rental Property & Lease Tracker Team")
    email_from_address: str = os.getenv("EMAIL_FROM_ADDRESS", os.getenv("GMAIL_USERNAME", ""))

    @property
    def is_smtp_configured(self) -> bool:
        return bool(
            self.gmail_username
            and self.gmail_app_password
            and "your-account@gmail.com" not in self.gmail_username
            and "xxxx-xxxx" not in self.gmail_app_password
        )


settings = Settings()
