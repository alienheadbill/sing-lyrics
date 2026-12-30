# Install Sing from a Windows PC

This is [nchgn/sing](https://github.com/nchgn/sing) (MIT, commit 51d4019) plus:

- `.github/workflows/build.yml`: builds the app on GitHub's Macs.
- `Shared/SnapshotStore.swift`: lets the Home Screen widget find its data after a sideloading tool re-signs the app.

## 1. Create your Spotify key (once)

1. Open <https://developer.spotify.com/dashboard> and choose **Create app**. The account needs Premium.
2. Any name and description. Redirect URI, exactly: `sing-login://callback`
3. Tick **Web API**, save, and copy the **Client ID**. Never share or use the Client Secret.

## 2. Download the app

On GitHub: **Actions** > latest green **Build iPhone app** run > **Artifacts** > **Sing-iPhone-app**.
Unzip it to get `Sing.ipa`.

## 3. Install it

1. Install iTunes and iCloud from Apple's website, not the Microsoft Store. Sideloadly's site links both.
2. Install Sideloadly from <https://sideloadly.io>.
3. Connect the iPhone by USB, unlock it, and tap **Trust**.
4. Drag `Sing.ipa` into Sideloadly, enter your Apple ID, and press **Start**. Do not tick **Remove Extensions**: the Lock Screen lyrics are an extension.
5. On the iPhone: **Settings > Privacy & Security > Developer Mode** on, then restart.
6. **Settings > General > VPN & Device Management** > your Apple ID > **Trust**.

## 4. Use it

1. Open Sing > **Advanced** > paste the Client ID > **Log in with Spotify**.
2. Play a song in Spotify, tap **Start** in Sing, allow Live Activities, then lock the phone.
3. Widget: hold the Home Screen > **Edit** > **Add Widget** > **Sing**.

If the lyrics run early (Bluetooth), raise the delay in Sing.

## Limits

- A free Apple account's install lasts 7 days. Sideloadly can renew it automatically while the PC is on.
- A session lasts up to 8 hours, then tap **Start** again.
- The Home Screen widget can lag, because iOS limits widget updates.
