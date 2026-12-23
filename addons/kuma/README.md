# Uptime Kuma add-on

Pauses this machine's Uptime Kuma monitors just before it sleeps or powers off, and resumes them
when it is back, so a planned sleep is not reported as an outage.

Needs Node.js (the installer runs `npm install` for the helper, `autosleep-kuma-suppress`).

1. `sudo cp /etc/server-autosleep/kuma.conf.example /etc/server-autosleep/kuma.conf`
2. `sudo chmod 600 /etc/server-autosleep/kuma.conf`, then fill in `KUMA_URL`, `KUMA_USER`,
   `KUMA_PASS`, and `KUMA_TAG` or `KUMA_NAMES` to choose the monitors.
3. Check it: `sudo autosleep-kuma-suppress status` lists the monitors it would act on.
4. `sudo autosleep-addon enable kuma`

Without `kuma.conf` the add-on does nothing. A resume that fails is tried again every cycle until
it works, so a monitor is not left paused. A pause is tried once, with 7 seconds to finish.
What the helper says goes to the journal: `journalctl -t autosleep-kuma`.
