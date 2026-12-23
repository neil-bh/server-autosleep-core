# Jellyfin add-on

Keeps the machine awake while Jellyfin has something loaded to play, playing or paused.

1. In Jellyfin: Dashboard, API Keys, create a key.
2. Put it in a file only root can read:
   `sudo install -m 600 /dev/null /etc/server-autosleep/jellyfin.key`, then write the key into it.
3. `sudo autosleep-addon enable jellyfin`

Settings, in `/etc/server-autosleep/config` (both optional):

| Key | Default | Meaning |
|---|---|---|
| `JELLYFIN_URL` | `http://127.0.0.1:8096` | Where Jellyfin answers. |
| `JELLYFIN_KEY_FILE` | `/etc/server-autosleep/jellyfin.key` | The file holding the API key. |

The journal line shows `jellyfin=2 playing`, `jellyfin=off` (no key) or `jellyfin=ERR(...)`. An
error never keeps the machine up: a Jellyfin that cannot be reached has no viewer.
