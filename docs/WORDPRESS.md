# Share a capture with WordPress

Connect one or more sites under **Settings → Cloud → WordPress → Connect a Site**. Use the canonical HTTPS home address, including a subdirectory if applicable. The site needs the standard `/wp-json/` API, application passwords, and an account with permission to upload files. Redirects are refused. If the website and WordPress installation use different addresses, check the API path with the site administrator.

Choose **Continue in Browser** to approve a new application password, or use an existing dedicated [WordPress application password](https://developer.wordpress.org/rest-api/using-the-rest-api/authentication/). Never paste your everyday account password into the app. CH93 Shot stores each connection in your Mac’s Keychain. Reconnecting the same account refreshes the site’s available destinations.

## Choose a destination

In Annotate or the video editor, click the globe. In Quick Access or History, open the capture’s context menu and choose **Upload to WordPress**. Pick a site and how to share this capture. The cloud button, ⌘U, and automation settings keep their current destination.

- **Media Library** uploads the file and copies its direct URL. Anyone with a public media URL may be able to download the original uploaded file.
- **Shared Library** uploads the file and registers its attachment ID with PressShot. CH93 Shot copies the resulting share page. People who have Library access on the site can see the shot.
- **VideoPress** appears for recordings when the site advertises its VideoPress upload endpoint. It requires an eligible site and video plan. CH93 Shot requests a short-lived ticket from the site, then sends video chunks to WordPress.com. A temporary interruption triggers a check of the server’s offset and a bounded retry within the same transfer. Quitting the app ends the transfer. Check the site before restarting a canceled upload.
- **VideoPress + shared Library** registers the uploaded recording with PressShot and copies its share page.

**To share unsaved edits, use the editor.** Quick Access and History share the file on disk. Leave automatic uploads off when you need to redact a capture. The editors render a separate copy before uploading. A canceled operation can leave a file on the site if the transfer already reached it.

## Enable the PressShot Library

The [PressShot plugin](https://github.com/dhanson-wp/pressshot-plugin) handles folders, tags, and expiring share links. The app uses the source name `ch93-shot`. An administrator can allow this source using the plugin’s [registration filter](https://github.com/dhanson-wp/pressshot-plugin/blob/main/docs/shot-marker.md).

1. Install and activate PressShot on the site. Follow the plugin instructions for permalinks, access, and page caching.
2. Copy [ch93-shot-source.php](../integrations/wordpress/ch93-shot-source.php) directly into `wp-content/mu-plugins/` on that site. The file adds the source name and preserves the plugin’s existing permissions. No change to PressShot itself is needed.
3. Connect or reconnect the site in CH93 Shot. Try a nonsensitive test image and choose **Shared Library**.
4. Choose **Settings → Cloud → WordPress → WordPress Uploads → Manage** to move a shot, add or remove existing tags, or set its share link expiration. Use **Open Library** to create folders or tags, review the full collection, or revoke links. It opens the default `/shots/` path. If your site uses a custom path, use that address in your browser.

If registration failed after the file uploaded, fix the site configuration and select **Retry Library** on the existing upload. That reuses the attachment. Registering after revocation can create a new link. **Copy File Link** deliberately bypasses the share page. Expiring or revoking a share page cannot recall a downloaded copy, a public media URL, or access granted by a shared folder.

## Disconnect

The local WordPress history includes filenames, site addresses, attachment IDs, and URLs. Disconnecting a site removes its local connection and upload history. Revoke its application password in your WordPress profile and use the website to remove uploaded files or share links. The app never installs plugins, changes account settings, or enables automatic WordPress uploads.
