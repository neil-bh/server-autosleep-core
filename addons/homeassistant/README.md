# Home Assistant: wake button and sleep state

An optional package for Home Assistant. It gives you a **wake button**, an **online/offline
indicator**, and a card that says **when the server went offline and whether the wake will be
instant (S3) or a cold boot (S5)**.

A ping cannot tell S3 from S5: both look unreachable. So `autosleepd` pushes the state it is
about to enter to a Home Assistant webhook in the instant before it sleeps or powers off. The push
is best-effort: if Home Assistant is down nothing happens, and its own ping still tracks
online/offline.

## Apply

1. In [`server_autosleep.yaml`](./server_autosleep.yaml), set the three values marked `CHANGE`: the
   server's MAC address, your LAN's broadcast address and the server's IP address.
2. Copy it to `<HA config>/packages/server_autosleep.yaml`.
3. Make sure `configuration.yaml` has:
   ```yaml
   homeassistant:
     packages: !include_dir_named packages
   ```
4. **Developer Tools → YAML → Check Configuration**, then **Restart**.
5. On the server, set in `/etc/server-autosleep/config`:
   `HA_STATE_WEBHOOK=http://<home-assistant>:8123/api/webhook/server-state-report`
   then turn the add-on on: `sudo autosleep-addon enable homeassistant`
6. **Developer Tools → States**: confirm `switch.server_wol`, `sensor.server_status` ("Awake" /
   "Asleep (S3)" / "Off (S5)" with `since`, `offline_for`, `wake_type`) and
   `sensor.server_reported_state`.
7. Add the sample card at the bottom of the package file to a dashboard.

If Check Configuration complains about a duplicate `automation` key (setups that also use
`automation: !include automations.yaml`), delete the `automation:` block from the package and create
it in the UI instead: trigger Webhook with id `wake-server`, action `switch.server_wol` turn on.

## Test the wake

- Tap the `switch.server_wol` toggle.
- From a script: `curl -X POST -m5 http://<home-assistant>:8123/api/webhook/wake-server`. The webhook
  is POST-only, so a link prefetch or a scanner cannot wake the server with a GET.
- If it does not wake, change `broadcast_address` to `255.255.255.255` and restart Home Assistant.

## Notes

- Both webhooks are `local_only`. The state webhook is unauthenticated: the worst a spoofed state
  can do is show the wrong card. It cannot wake or strand the server.
- Check once that the server does not answer ping while in S3. Some network cards reply in their
  low-power wake mode, and the card would then read "Awake" during S3.
