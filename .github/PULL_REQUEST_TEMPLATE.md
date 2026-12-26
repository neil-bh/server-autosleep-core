## What and why

<!-- One or two sentences. Link the issue or discussion if there is one. -->

## Checklist

- [ ] `tools/check` passes locally (the gate)
- [ ] New or changed behaviour has a test
- [ ] The plug-in contract (`docs/CONTRACT.md`), the config keys and the command-line options are unchanged, or
      the change is called out above and was discussed first
- [ ] Docs updated if behaviour, an option or a setting changed (`README.md`, `docs/`, `CHANGELOG.md`, and
      `docs/OVERLAY.md` for an extension point)
- [ ] Nothing personal or specific to one machine: no secrets, host names, addresses or home directories
- [ ] I am happy for this to be licensed under the MIT licence, as described in `CONTRIBUTING.md`

A change to when the machine sleeps or powers off, or to waking it, needs a note on how you checked it on real
hardware: the tests never suspend anything.
