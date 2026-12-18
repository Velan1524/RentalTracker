# Lease Tracker Backend (FastAPI + Gmail SMTP + Argon2id)

## Setup
```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
```

Edit `.env` with:
- `SECRET_KEY`: a long random secret string (`python3 -c "import secrets; print(secrets.token_hex(32))"`)
- `GMAIL_USERNAME`: your Gmail address
- `GMAIL_APP_PASSWORD`: a 16-character Gmail **App Password** (Google Account > Security > 2-Step Verification > App passwords)
- `PUBLIC_BASE_URL`: `http://127.0.0.1:8000` for local Simulator testing, or your HTTPS tunnel/domain (e.g., ngrok or production domain) for Universal Links & physical device testing
- `APPLE_TEAM_ID`: your 10-character Apple Developer Team ID for Universal Links (`/.well-known/apple-app-site-association`)

## Run Server
```bash
source .venv/bin/activate
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

## Run Tests
```bash
source .venv/bin/activate
pytest -v
```
