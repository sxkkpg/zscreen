# Security

## What the app does on the network
- Joins the bike's Wi-Fi (you do this in iOS Settings).
- Opens TCP ports 10920–10922 on the Wi-Fi interface only, and accepts connections only from the
  dash that answered the probe on port 10930 (or another address on the same /24).
- Makes no Internet requests. No analytics, no accounts, no tracking.

## Data on the phone
- Bike Wi-Fi name and password (from the QR code) are stored in the app's local settings.
- Optional dashboard background photo is stored in the app's own folder.
- Location is used for speed and heading on the dashboard and is not stored or sent anywhere.

## Reporting a problem
Open an issue without personal details (Wi-Fi password, HUID, serial numbers). If the report
needs them, say so in the issue and we will agree on a private channel.
