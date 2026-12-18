from __future__ import annotations

from email.message import EmailMessage
from email.utils import formataddr
import html
import logging
import smtplib
import ssl
from urllib.parse import quote
from .config import Settings, settings

logger = logging.getLogger("rental_tracker.email")


class EmailDeliveryError(RuntimeError):
    pass


def build_reset_link(raw_token: str, config: Settings = settings) -> str:
    encoded_token = quote(raw_token, safe="")
    return f"{config.public_base_url}/reset-password?token={encoded_token}"


def build_password_reset_email(recipient_email: str, raw_token: str, config: Settings = settings) -> EmailMessage:
    reset_url = build_reset_link(raw_token, config)
    escaped_url = html.escape(reset_url, quote=True)

    message = EmailMessage()
    message["Subject"] = "Reset Your Rental Property Tracker Password"
    from_address = config.email_from_address or config.gmail_username
    message["From"] = formataddr((config.email_from_name, from_address))
    message["To"] = recipient_email

    plain_text = (
        "Hello,\n\n"
        "We received a request to reset your Rental Property & Lease Tracker account password.\n\n"
        "Click the button below to securely reset your password.\n\n"
        f"[Reset Password]\n{reset_url}\n\n"
        "If you did not request this change, you can safely ignore this email.\n\n"
        "Thank you,\n"
        "Rental Property & Lease Tracker Team."
    )

    html_body = f"""\
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Reset Your Rental Property Tracker Password</title>
</head>
<body style="margin:0;padding:24px;background-color:#F4F5FA;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#1C1E26;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:560px;margin:0 auto;background:#FFFFFF;border-radius:16px;overflow:hidden;box-shadow:0 6px 20px rgba(28,30,38,0.08);">
    <tr>
      <td style="padding:28px 32px;background:linear-gradient(135deg,#4F45E6,#0FB3A8);color:#FFFFFF;">
        <h1 style="margin:0;font-size:20px;font-weight:700;">Rental Property &amp; Lease Tracker</h1>
      </td>
    </tr>
    <tr>
      <td style="padding:32px;font-size:15px;line-height:1.6;color:#2C303A;">
        <p style="margin:0 0 16px 0;">Hello,</p>
        <p style="margin:0 0 16px 0;">We received a request to reset your Rental Property &amp; Lease Tracker account password.</p>
        <p style="margin:0 0 24px 0;">Click the button below to securely reset your password.</p>
        <p style="margin:0 0 28px 0;text-align:center;">
          <a href="{escaped_url}"
             style="display:inline-block;padding:14px 28px;border-radius:12px;background:linear-gradient(135deg,#4F45E6,#0FB3A8);color:#FFFFFF;text-decoration:none;font-weight:600;font-size:15px;">
            Reset Password
          </a>
        </p>
        <p style="margin:0 0 16px 0;color:#5C6270;font-size:14px;">This link will expire in {config.reset_token_expire_minutes} minutes and can only be used once.</p>
        <p style="margin:0 0 20px 0;">If you did not request this change, you can safely ignore this email.</p>
        <p style="margin:0;">Thank you,<br />Rental Property &amp; Lease Tracker Team.</p>
      </td>
    </tr>
  </table>
</body>
</html>
"""

    message.set_content(plain_text)
    message.add_alternative(html_body, subtype="html")
    return message


def send_password_reset_email(recipient_email: str, raw_token: str, config: Settings = settings) -> None:
    if not config.is_smtp_configured:
        logger.error("Gmail SMTP credentials are not configured; password reset email could not be dispatched.")
        raise EmailDeliveryError("Gmail SMTP credentials are not configured on the server.")

    message = build_password_reset_email(recipient_email, raw_token, config)
    ssl_context = ssl.create_default_context()

    try:
        if config.gmail_smtp_port == 465:
            with smtplib.SMTP_SSL(config.gmail_smtp_host, config.gmail_smtp_port, context=ssl_context, timeout=15) as server:
                server.login(config.gmail_username, config.gmail_app_password)
                server.send_message(message)
        else:
            with smtplib.SMTP(config.gmail_smtp_host, config.gmail_smtp_port, timeout=15) as server:
                server.ehlo()
                server.starttls(context=ssl_context)
                server.ehlo()
                server.login(config.gmail_username, config.gmail_app_password)
                server.send_message(message)
        logger.info("Password reset email dispatched via Gmail SMTP.")
    except smtplib.SMTPException as exc:
        logger.error("Gmail SMTP delivery failed: %s", exc.__class__.__name__)
        raise EmailDeliveryError("Failed to send password reset email via Gmail SMTP.") from exc
