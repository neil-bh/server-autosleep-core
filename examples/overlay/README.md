# Example overlay

A minimal private overlay for Server Auto Sleep. Copy this folder into a repository of your own and edit it;
[docs/OVERLAY.md](../../docs/OVERLAY.md) explains the idea and has the commands.

| File | What it is |
|---|---|
| `overlay/CORE` | the pin: which core commit to install. You create it (it is not in this example) |
| `overlay/config` | your settings; it becomes `/etc/server-autosleep/config` |
| `overlay/addons` | the bundled add-ons to turn on, one per line |
| `overlay/checks.d/`, `overlay/hooks.d/` | your own checks and hooks |
| `overlay/install.sh` | installs the pinned core, then applies the rest |

The core's gate runs this example against a staged folder (`tools/test-overlay`), so it keeps working.
